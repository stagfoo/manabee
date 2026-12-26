import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:manabee/models.dart';
import 'package:manabee/services/dictionary.dart';
import 'package:manabee/services/jisho.dart';

void main() {
  test('online search is off by default and stays off in old settings', () {
    expect(Settings().onlineSearch, isFalse);
    expect(Settings.fromJson({'rightToLeft': true}).onlineSearch, isFalse);
    expect(Settings.fromJson({'onlineSearch': true}).onlineSearch, isTrue);
    expect(Settings(onlineSearch: true).toJson()['onlineSearch'], isTrue);
  });

  test('with online search off, English never reaches jisho.org', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('{"data":[]}', 200);
    });
    final dict = AppDictionary(
      jisho: Jisho(client: client),
      online: () => false,
    );
    await expectLater(
      dict.lookup('dog'),
      throwsA(
        isA<LookupException>().having(
          (e) => e.message,
          'message',
          englishSearchOff,
        ),
      ),
    );
    expect(calls, 0);
  });

  test('with online search on, English goes to jisho.org', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('{"data":[]}', 200);
    });
    final dict = AppDictionary(
      jisho: Jisho(client: client),
      online: () => true,
    );
    expect(await dict.lookup('dog'), isEmpty);
    expect(calls, 1);
  });
}
