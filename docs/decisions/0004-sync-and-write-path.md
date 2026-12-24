# 0004 — Sync: apps read and write through functions, one counter per group

Date: 2026-12-23 · Status: accepted · Adds to: 0001 · Replaces: "pull by `updated_at`" in the first
version of ARCHITECTURE.md

## Context
FairNex works offline. Two people may edit the same expense without a connection and must still end
with the same balances. The first design pushed rows table by table and pulled rows changed since the
last `updated_at`. That loses data:
- `updated_at` is the start of a transaction. One that commits late lands behind the cursor and is never
  pulled. Neither are the older rows of a group someone joins later.
- Every Data API request is its own transaction, so an expense and its shares cannot be saved together.
- A retry after a lost answer overwrites the edit someone else made in between.

## Decision
The exact keys, answers and errors are in [SYNC_CONTRACT.md](../SYNC_CONTRACT.md).

### What the API shows
- Only the schema `api`. It holds functions and never a table or a view, so apps cannot ask for tables at all, not
  even for reading. Every function limits what one call may do, and there must be no way around these limits.
- The functions in `api` are thin and `security invoker`. Tables stay in `public`. Row Level Security and a
  `select` right still protect them there: as a second wall, and because the functions that read run with the
  rights of the caller.
- A migration sets the schema on the role of the API (`pgrst.db_schemas` on `authenticator`). That wins over the
  settings of the project, so a forgotten setting cannot open the tables.
- This setting belongs to the role on one server. A dump of the database does not contain it, although the migration
  counts as applied in the restored database. So whoever restores a backup into another project sets it again before
  apps use it. The step is in [phase-2-social.md](../phases/phase-2-social.md).

### Writing
- Every write goes through one function per thing: `save_profile`, `save_group`, `save_group_member`,
  `save_expense`, `add_settlement`. These work offline through the outbox.
- Only online, after everything that waits is sent: friend requests, removing a member, leaving or
  deleting a group, changing the currency of a group that is already on the server.
- `api.save_x(p_op_id uuid, p_device_id uuid, p_device_seq bigint, p jsonb) returns jsonb` is a thin
  `security invoker` wrapper. The work happens in `private.save_x`, a `security definer` function with
  `search_path = ''` in the schema `private`, which the API does not expose.
- Every `private.save_x` takes the same steps. `private.begin_write` does the first four: signed in and
  account active, payload under 64 KB, known operation, daily limit. Then the function itself locks the
  group, checks the membership, calls `private.accept_counter` (late request), saves, and ends with
  `private.finish_write`.
  - The 64 KB are the size of the stored `jsonb`, which can be up to about a third larger than its text. No
    function may turn a whole payload into a text: the number `1e131071` is tiny as `jsonb` and 131,072 digits
    as a text.
  - It claims the operation id with an insert. A second copy of the same request therefore waits for the
    first one and gets the same stored answer.
  - A request is late when its counter is lower than the last one from this device for this row.
- **Payload:** a missing key means "unchanged", `null` means "clear". Lists (payers, splits, items) always
  come complete and are replaced as a whole. Deleting an expense is `save_expense` with
  `"deleted": true`. It carries the whole expense, so it leaves a normal row with `deleted_at` even for
  an id the server never saw.
- **Answer:** `{"status": "ok" | "gone" | "stale", "rev": number | null}`. `gone`: somebody deleted it.
  `stale`: an older request that arrived late. `rev` is the number the row has on the server after this
  request, or null for a row without one (the profile). The server stores the answer with the operation
  id, so a retry gets the same one.
- Answers and counters are kept for 90 days. After that a retry counts as a new request. So every write
  function must cope with an id that is already there: the same payment again answers `ok`, never a
  duplicate-key error.
- **Errors:** `raise sqlstate 'PT4xx' using message = '<key>'`. The key is translated by the app.

### Order and conflicts
- The last change to **reach the server** wins, for the whole expense. Clocks of devices are never
  compared. A deleted expense stays deleted.
- Each device has a random id and a counter in its local database, one pair per user, created and wiped
  together. The server keeps the last counter in a private table with the key (user, device, row) and
  never returns it.
- Ids come from the app, so everything can be created offline. They are random UUIDs, with two
  exceptions, so that two phones that do the same thing offline create the same row:
  - a real member: UUID v5, namespace = group id, name = user id as lower-case text;
  - the undo of a payment: UUID v5, namespace = payment id, name = `reversal`.
- The server makes the ids of what only exists online: a friendship (random) and the hidden group of two friends
  (UUID v5 of both user ids, so there is only one per pair).

### Reading
- `groups.rev` rises by one with every change in a group, under the row lock of the group. Commit order
  is therefore number order. Members, expenses and payments carry the number of their last change.
- `api.sync_overview()` returns `epoch`, my profile, my groups with their `rev`, friends and requests.
  `api.sync_group(p_group_id, p_after, p_limit)` returns one page of changes. Both are
  `stable security invoker`.
- `rev` is the only cursor. `updated_at` is for display.
- `epoch` changes only when a backup is restored. The numbers on the server are then lower than before,
  so every device starts again: see rule 8.
- While a group is open, a private Realtime message says "group changed" without any content. The app
  then pulls as usual.

### Rules for the app
1. A pulled row is skipped while a local change to it waits. Otherwise it is applied when its number is
   the same or higher.
2. The cursor moves only if it still has the value the page was requested with, in the same local
   transaction. After a push answer with number R it becomes at most R - 1. A row that was skipped under rule 1
   has to come again. It may have a higher number, or exactly R: the answer may be about the work of somebody
   else, for example the same undo from another phone (SYNC_CONTRACT.md, section 7).
3. Before each request, and before using each answer, the signed-in user must be the owner of the open
   database. If not: stop, change nothing, show "Sign in again".
4. Errors are read by code. The client passes on the HTTP status only when the body has no code.
   - 42501, 401, PT401 and PGRST30x stop the run: "Sign in again".
   - PT403 with the message `account_disabled` stops it too. The waiting changes stay as they are, and the
     app says that the account is disabled.
   - No answer, 408, 429, PT429, PT5*, 5xx, 40*, 53*, 57*, PGRST00x, PGRST106 and PGRST202 are tried again.
   - Other PT4xx, 22* and 23* mean rejected.
   - Any other code is tried again and counts as rejected after five times in a row.
   - `not_a_member` is not a rejection. The next overview decides: if it does not list the group, rule 7
     removes it, and otherwise the change is sent again. The same change gets only two chances in one run.
   - After `daily_limit` the run goes on with other changes, because one of them can count more than all the
     rest. It stops after three of one kind, or after one group or payment. In the next run these changes come
     last within their kind.
5. Answers: `ok` clears the waiting change, if it is still the one that was sent. `gone` also marks the
   local row as deleted. `stale` never counts as saved: if the change that was sent is still the waiting
   one, it is sent again with a new operation id and counter; otherwise the answer is ignored. `stale` twice
   in a row for the same change means that a copy of this database uses the same device id: then the app takes
   a new device id first. The same holds for calls that work only online, but there the person has to tap
   again. We accept one case: a request from before the new device id that arrives after a newer change of the
   same row wins, because the server counts for each device. That needs a copied browser and a very slow
   request at once.

   A change of a profile or a group holds only the changed fields. When such a request gets no answer, it is
   repeated exactly as it was, and what the person has changed since goes out after it as a change of its own.
   Together they would bring the first fields back over what somebody else has saved in between. Only when the
   server says that it did not save the first request, the two become one again.
6. A rejected change stays visible as "Not saved for the others", with "Try again" and "Discard". It counts
   in the balance unless its currency differs from the group's. "Discard" deletes the local copy. If the
   server never had the row (it has no number, and no pulled version of it was skipped), that is all.
   Otherwise the group's cursor goes back to 0 in the same transaction, and the group shows no balance
   until it is completely loaded again. A change that names something the server never had can never be
   sent. So "Discard" takes it along, after a question.
7. A group is removed from the device only if it had a server number before the question was sent. Another
   browser tab may just have created it. The other reason is `not_a_member` for a group without a
   number: the server had it once and does not make it again.
8. New `epoch`: delete every row that is not waiting, except the group and members that a waiting change
   needs. Forget the numbers of the rows that stay, set all cursors to 0 and load everything again. Nothing is
   sent to a group before that. What stayed and is not on the server goes out like something new, with all
   keys. A hidden group cannot be sent: it goes with its changes, and the app says how many. Rejected changes
   and requests without an answer wait again like new ones: the server that has judged them is gone.

## Alternatives considered
- **`updated_at` with an overlap window**: simple, but only probably correct.
- **Transaction ids (`xid8`)**: correct, but break when the database moves to another server.
- **Write policies on the tables**: shorter, but the sums cannot be checked, and a changed app could set
  `created_by` or a role.
- **CRDT or a sync product**: more than a bill needs, and one more backend.

## Consequences
- Tables have a select policy and no write policies. Tests prove that direct writes fail, and that the API shows
  neither a table nor another schema.
- Whatever an app needs to read gets a function, or a place in the answer of one that exists.
- One lock per group: writers in the same group wait for each other for a few milliseconds.
- A phone that was offline for days can overwrite a newer edit. The activity log shows who changed what.
- Security definer functions skip Row Level Security. Every one of them needs a test with a stranger.
- The app's fake server must follow the same rules. The same contract tests run against both.
