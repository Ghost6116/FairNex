// Profile pictures against the real storage service, over HTTP like a changed app would ask. The rules in the
// database alone: supabase/tests/avatars.test.sql.
// Run it with: bash scripts/test_backend.sh
import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import 'package:user_app/core/config/app_config.dart';
import 'package:uuid/uuid.dart';

import 'support/local_backend.dart';

const _jpeg = FileOptions(contentType: 'image/jpeg');
final _picture = Uint8List.fromList([0xFF, 0xD8, 0xFF, 1, 2, 3, 0xFF, 0xD9]);

void main() {
  allowLocalBackendOnly();

  group('the own folder', () {
    late LocalPerson ana;

    setUp(() async => ana = await LocalPerson.signUp());

    test('a picture is added, shown, exchanged and removed', () async {
      final first = _newPath(ana);
      await _upload(ana, first);
      await ana.write('save_profile', {'avatar_path': first});

      expect(
        await ana.client.storage.from('avatars').download(first),
        _picture,
      );
      expect(await _list(ana, ana), [first]);
      expect((await ana.overview())['me'], containsPair('avatar_path', first));

      final second = _newPath(ana);
      await _upload(ana, second);
      await ana.write('save_profile', {'avatar_path': second});
      await ana.client.storage.from('avatars').remove([first]);
      expect(await _list(ana, ana), [second]);

      await ana.write('save_profile', {'avatar_path': null});
      await ana.client.storage.from('avatars').remove([second]);
      expect(await _list(ana, ana), isEmpty);
      expect((await ana.overview())['me'], containsPair('avatar_path', null));
    });

    test('nobody can replace or move a file', () async {
      final path = _newPath(ana);
      await _upload(ana, path);

      final answers = {
        'again': await _post(ana, 'object/avatars/$path'),
        'upsert': await _post(
          ana,
          'object/avatars/$path',
          headers: {'x-upsert': 'true'},
        ),
        'update': await _send('PUT', 'object/avatars/$path', person: ana),
        'move': await _sendJson(ana, 'object/move', {
          'bucketId': 'avatars',
          'sourceKey': path,
          'destinationKey': _newPath(ana),
        }),
      };

      _expectAllRefused(answers);
      expect(await _list(ana, ana), [path]);
    });

    test('only a small JPEG with the right name', () async {
      final answers = {
        'too large': await _send(
          'POST',
          'object/avatars/${_newPath(ana)}',
          person: ana,
          body: Uint8List(204801),
        ),
        'another type': await _send(
          'POST',
          'object/avatars/${_newPath(ana)}',
          person: ana,
          contentType: 'image/png',
        ),
        'another name': await _post(ana, 'object/avatars/${ana.id}/me.jpg'),
        'no folder': await _post(
          ana,
          'object/avatars/${const Uuid().v4()}.jpg',
        ),
        'other data next to it': await _post(
          ana,
          'object/avatars/${_newPath(ana)}',
          headers: {
            'x-metadata': base64Encode(utf8.encode('{"note": "hello"}')),
          },
        ),
      };

      _expectAllRefused(answers);
      expect(await _list(ana, ana), isEmpty);

      final largest = await _send(
        'POST',
        'object/avatars/${_newPath(ana)}',
        person: ana,
        body: Uint8List(204800),
      );
      expect(largest.statusCode, 200);
    });

    test('no packed file and none for public caches', () async {
      // Whoever loads it would get the unpacked one, which can be a thousand times as large.
      final packed = Uint8List.fromList(gzip.encode(Uint8List(1000000)));
      final answers = {
        'packed': await _send(
          'POST',
          'object/avatars/${_newPath(ana)}',
          person: ana,
          headers: {'Content-Encoding': 'gzip'},
          body: packed,
        ),
        'packed, sent as a form': await _sendForm(
          ana,
          'object/avatars/${_newPath(ana)}',
          {'contentEncoding': 'gzip'},
          packed,
        ),
        'for public caches': await _post(
          ana,
          'object/avatars/${_newPath(ana)}',
          headers: {'Cache-Control': 'public, max-age=31536000'},
        ),
        'for public caches, sent as a form': await _sendForm(
          ana,
          'object/avatars/${_newPath(ana)}',
          {'cacheControl': '60, public'},
          _picture,
        ),
      };

      for (final MapEntry(key: what, value: answer) in answers.entries) {
        expect(_refusal(answer), (403, 'metadata_not_allowed'), reason: what);
      }
      expect(await _list(ana, ana), isEmpty);
    });

    test(
      'the owner gets no link either: it would outlive the account',
      () async {
        final path = _newPath(ana);
        await _upload(ana, path);
        final link = {'expiresIn': 60};

        final one = await _sendJson(ana, 'object/sign/avatars/$path', link);
        final many = await _sendJson(ana, 'object/sign/avatars', {
          ...link,
          'paths': [path],
        });

        _expectAllRefused({'one': one});
        expect(many.body, isNot(contains('token=')));
        expect(
          await ana.client.storage.from('avatars').download(path),
          _picture,
        );
      },
    );

    test('adding and deleting comes to an end each day', () async {
      final storage = ana.client.storage.from('avatars');
      // Every file counts as 20 of 2,000 writes. One round is three files at most.
      var stored = 0;
      http.Response? refusal;
      while (refusal == null && stored <= 100) {
        final paths = [for (var i = 0; i < 3; i++) _newPath(ana)];
        final answers = await Future.wait([
          for (final path in paths) _post(ana, 'object/avatars/$path'),
        ]);
        stored += answers.where((answer) => answer.statusCode == 200).length;
        refusal = answers
            .where((answer) => answer.statusCode != 200)
            .firstOrNull;
        await storage.remove(paths);
      }

      expect(_refusal(refusal!), (403, 'daily_limit'));
      expect(stored, 100);
    });

    test(
      'never more than three files, also with uploads at the same moment',
      () async {
        final answers = await Future.wait([
          for (var i = 0; i < 10; i++)
            _post(ana, 'object/avatars/${_newPath(ana)}'),
        ]);

        expect(
          answers.where((answer) => answer.statusCode == 200),
          hasLength(3),
        );
        expect(await _list(ana, ana), hasLength(3));

        final next = await _post(ana, 'object/avatars/${_newPath(ana)}');
        expect(_refusal(next), (403, 'too_many_pictures'));
        final path = (await _list(ana, ana)).first;
        await ana.client.storage.from('avatars').remove([path]);
        await _upload(ana, _newPath(ana));
      },
    );

    test('no other way to add a file', () async {
      final path = _newPath(ana);
      await _upload(ana, path);

      final answers = {
        'copy': await _sendJson(ana, 'object/copy', {
          'bucketId': 'avatars',
          'sourceKey': path,
          'destinationKey': _newPath(ana),
        }),
        'a link for an upload': await _sendJson(
          ana,
          'object/upload/sign/avatars/${_newPath(ana)}',
          {},
        ),
        'in parts': await _send(
          'POST',
          'upload/resumable',
          person: ana,
          headers: {
            'Tus-Resumable': '1.0.0',
            'Upload-Length': '100',
            'Upload-Metadata': [
              for (final MapEntry(:key, :value) in {
                'bucketName': 'avatars',
                'objectName': _newPath(ana),
                'contentType': 'image/jpeg',
              }.entries)
                '$key ${base64Encode(utf8.encode(value))}',
            ].join(','),
          },
          contentType: 'application/offset+octet-stream',
          body: Uint8List(0),
        ),
      };

      _expectAllRefused(answers);
      expect(await _list(ana, ana), [path]);
    });
  });

  group('the picture of somebody else', () {
    late LocalPerson ana;
    late LocalPerson ben;
    late String picture;
    late String otherFile;

    setUp(() async {
      ana = await LocalPerson.signUp();
      ben = await LocalPerson.signUp();
      picture = _newPath(ana);
      otherFile = _newPath(ana);
      await _upload(ana, picture);
      await _upload(ana, otherFile);
      await ana.write('save_profile', {'avatar_path': picture});
    });

    /// Everything except opening the picture. Nobody but Ana may do this, whoever it is.
    Future<void> expectClosed(LocalPerson? person) async {
      final link = {'expiresIn': 60};
      final answers = {
        'open another file': await _get(person, 'object/avatars/$otherFile'),
        'public': await _get(person, 'object/public/avatars/$picture'),
        'details': await _get(person, 'object/info/avatars/$picture'),
        'link': await _sendJson(person, 'object/sign/avatars/$picture', link),
        'copy': await _sendJson(person, 'object/copy', {
          'bucketId': 'avatars',
          'sourceKey': picture,
          'destinationKey': _newPath(person ?? ana),
        }),
        'move': await _sendJson(person, 'object/move', {
          'bucketId': 'avatars',
          'sourceKey': picture,
          'destinationKey': _newPath(person ?? ana),
        }),
        'add to the folder': await _post(
          person,
          'object/avatars/${_newPath(ana)}',
        ),
        'replace': await _send(
          'PUT',
          'object/avatars/$picture',
          person: person,
        ),
        'delete': await _send(
          'DELETE',
          'object/avatars/$picture',
          person: person,
        ),
      };
      _expectAllRefused(answers);

      // These two answer 200 with nothing in it.
      final links = await _sendJson(person, 'object/sign/avatars', {
        ...link,
        'paths': [picture],
      });
      expect(links.body, isNot(contains('token=')));
      await _send(
        'DELETE',
        'object/avatars',
        person: person,
        contentType: 'application/json',
        body: utf8.encode(
          jsonEncode({
            'prefixes': [picture, otherFile],
          }),
        ),
      );

      for (final prefix in ['', '${ana.id}/', ana.id.substring(0, 8)]) {
        for (final path in ['object/list/avatars', 'object/list-v2/avatars']) {
          final list = await _sendJson(person, path, {'prefix': prefix});
          expect(list.body, isNot(contains(ana.id)), reason: '$path $prefix');
          expect(
            list.body,
            isNot(contains(picture.split('/').last)),
            reason: '$path $prefix',
          );
        }
      }
      expect(await _list(ana, ana), unorderedEquals([picture, otherFile]));
    }

    Future<bool> canOpen(LocalPerson person) async {
      final answer = await _get(person, 'object/avatars/$picture');
      if (answer.statusCode == 200) {
        expect(answer.bodyBytes, _picture);
        return true;
      }
      // A file that does not exist gets the same answer, so nobody can find out by trying.
      final unknown = await _get(person, 'object/avatars/${_newPath(ana)}');
      expect(_refusal(answer), _refusal(unknown));
      return false;
    }

    /// Ana asks this person to become friends. Returns the id of the request.
    Future<Object?> askFor(LocalPerson person) async {
      await ana.write('request_friend', {'email': person.email});
      final requests = (await person.overview())['incoming_requests']! as List;
      return (requests.single as Map)['id'];
    }

    test('without a sign-in', () async {
      expect(
        (await _get(null, 'object/avatars/$picture')).statusCode,
        isNot(200),
      );
      await expectClosed(null);
    });

    test('a stranger', () async {
      expect(await canOpen(ben), isFalse);
      await expectClosed(ben);
    });

    test('a request, declined and then accepted', () async {
      final request = await askFor(ben);
      expect(await canOpen(ben), isTrue);

      await ben.write('answer_friend_request', {
        'id': request,
        'accept': false,
      });
      expect(await canOpen(ben), isFalse);
      await expectClosed(ben);

      await ben.write('answer_friend_request', {'id': request, 'accept': true});
      expect(await canOpen(ben), isTrue);
      await expectClosed(ben);

      await ana.write('save_profile', {'avatar_path': otherFile});
      expect(await canOpen(ben), isFalse, reason: 'It is an old one now');
    });

    test('a member of the group, and after leaving', () async {
      final request = await askFor(ben);
      await ben.write('answer_friend_request', {'id': request, 'accept': true});
      final groupId = const Uuid().v4();
      final memberId = const Uuid().v5(groupId, ben.id);
      await ana.write('save_group', {
        'id': groupId,
        'name': 'Lisbon Trip',
        'type': 'trip',
        'default_currency': 'EUR',
      });
      await ana.write('save_group_member', {
        'group_id': groupId,
        'id': memberId,
        'user_id': ben.id,
      });
      await ana.write('remove_friend', {'id': request});

      expect(await canOpen(ben), isTrue);
      await expectClosed(ben);

      await ben.write('remove_group_member', {
        'group_id': groupId,
        'id': memberId,
      });
      expect(await canOpen(ben), isFalse);
      await expectClosed(ben);
    });
  });
}

String _newPath(LocalPerson person) => '${person.id}/${const Uuid().v4()}.jpg';

/// Adds a file like the app does.
Future<void> _upload(LocalPerson person, String path) => person.client.storage
    .from('avatars')
    .uploadBinary(path, _picture, fileOptions: _jpeg);

/// What [person] finds in the folder of [owner].
Future<List<String>> _list(LocalPerson person, LocalPerson owner) async => [
  for (final file
      in await person.client.storage.from('avatars').list(path: owner.id))
    '${owner.id}/${file.name}',
];

Future<http.Response> _get(LocalPerson? person, String path) =>
    _send('GET', path, person: person, body: Uint8List(0));

Future<http.Response> _post(
  LocalPerson? person,
  String path, {
  Map<String, String> headers = const {},
}) => _send('POST', path, person: person, headers: headers);

Future<http.Response> _sendJson(
  LocalPerson? person,
  String path,
  Map<String, Object?> body,
) => _send(
  'POST',
  path,
  person: person,
  contentType: 'application/json',
  body: utf8.encode(jsonEncode(body)),
);

/// Sends a request to the storage service in the name of [person], by default with a picture.
Future<http.Response> _send(
  String method,
  String path, {
  LocalPerson? person,
  Map<String, String> headers = const {},
  String contentType = 'image/jpeg',
  Uint8List? body,
}) async {
  final request =
      http.Request(
          method,
          Uri.parse('${AppConfig.supabaseUrl}/storage/v1/$path'),
        )
        ..headers.addAll({
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': ?(person == null ? null : 'Bearer ${person.token}'),
          if (method != 'GET') 'Content-Type': contentType,
          ...headers,
        })
        ..bodyBytes = body ?? _picture;
  return http.Response.fromStream(await request.send());
}

/// Uploads [file] as a form, like supabase_flutter does.
Future<http.Response> _sendForm(
  LocalPerson person,
  String path,
  Map<String, String> fields,
  Uint8List file,
) async {
  final request =
      http.MultipartRequest(
          'POST',
          Uri.parse('${AppConfig.supabaseUrl}/storage/v1/$path'),
        )
        ..headers.addAll({
          'apikey': AppConfig.supabaseAnonKey,
          'Authorization': 'Bearer ${person.token}',
        })
        ..fields.addAll(fields)
        ..files.add(
          http.MultipartFile.fromBytes(
            '',
            file,
            filename: 'a.jpg',
            contentType: http.MediaType('image', 'jpeg'),
          ),
        );
  return http.Response.fromStream(await request.send());
}

/// The status and the reason. The service answers 400 to a lot, with the real status in the body.
(int, String) _refusal(http.Response answer) {
  final body = jsonDecode(answer.body) as Map<String, Object?>;
  return (
    int.tryParse('${body['statusCode']}') ?? answer.statusCode,
    '${body['message']}',
  );
}

void _expectAllRefused(Map<String, http.Response> answers) {
  for (final MapEntry(key: what, value: answer) in answers.entries) {
    expect(answer.statusCode, inInclusiveRange(400, 499), reason: what);
  }
}
