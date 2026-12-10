import 'package:flutter_test/flutter_test.dart';
import 'package:recon_android/engine/md5.dart';
import 'package:recon_android/engine/platforms.dart';
import 'package:recon_android/engine/recon_engine.dart';
import 'package:recon_android/main.dart';

void main() {
  group('MD5 RFC 1321 vectors', () {
    test('matches standard vectors', () {
      expect(md5Hex(''), 'd41d8cd98f00b204e9800998ecf8427e');
      expect(md5Hex('abc'), '900150983cd24fb0d6963f7d28e17f72');
      expect(
        md5Hex('myemailaddress@example.com'),
        '0bc83cb571cd1c50ba6f3e8a78ef1346',
      );
    });
  });

  group('Target validation & input detection', () {
    test('accepts valid targets', () {
      expect(validateTarget('johndoe'), isNull);
      expect(validateTarget('john_doe.99'), isNull);
      expect(validateTarget('user@example.com'), isNull);
      expect(validateTarget('https://github.com/octocat'), isNull);
      expect(validateTarget('1.1.1.1'), isNull);
    });

    test('rejects malicious or malformed targets', () {
      expect(validateTarget(''), isNotNull);
      expect(validateTarget('*'), isNotNull);
      expect(validateTarget('../../etc/passwd'), isNotNull);
      expect(validateTarget('x/../../evil'), isNotNull);
      expect(validateTarget('--help'), isNotNull);
      expect(validateTarget("user'test"), isNotNull);
      expect(validateTarget('user;id'), isNotNull);
      expect(validateTarget('user|cat'), isNotNull);
      expect(validateTarget('a' * 201), isNotNull);
    });

    test('detects input types accurately', () {
      expect(detectInputType('alice@example.com'), 'email');
      expect(detectInputType('+1 555-123-4567'), 'phone');
      expect(detectInputType('https://example.com'), 'url');
      expect(detectInputType('192.168.1.1'), 'ip');
      expect(detectInputType('octocat'), 'username');
    });
  });

  group('Engine helpers', () {
    test('has all 54 built-in platforms and 3 email platforms', () {
      expect(builtinPlatforms.length, 54);
      expect(emailPlatforms.length, 3);
      expect(reconGitHubRepos.length, 7);
    });

    test('extractNested handles maps and list indices', () {
      final sample = {
        'entry': [
          {'displayName': 'Jane Doe'},
        ],
        'data': {'total_karma': 420},
      };
      expect(extractNested(sample, 'entry.0.displayName'), 'Jane Doe');
      expect(extractNested(sample, 'data.total_karma'), 420);
      expect(extractNested(sample, 'entry.5.displayName'), isNull);
    });

    test('deduplicateResults boosts multi-source matches up to 99', () {
      final results = [
        ScanResult(
          platform: 'GitHub',
          category: 'Developer',
          profileUrl: 'https://github.com/octocat',
          exists: true,
          confidence: 95,
          source: 'recon',
          info: {'login': 'octocat'},
        ),
        ScanResult(
          platform: 'github',
          category: 'Developer',
          profileUrl: 'https://github.com/octocat',
          exists: true,
          confidence: 75,
          source: 'whatsmyname',
        ),
      ];
      final deduped = deduplicateResults(results);
      expect(deduped.length, 1);
      expect(deduped.first.confidence, 99);
      expect(deduped.first.source, 'recon+whatsmyname');
    });

    test('generateVariants creates expected patterns', () {
      final v = generateVariants('john_doe99');
      expect(v, isNotEmpty);
      expect(v.contains('johndoe99'), isTrue);
      expect(v.contains('john_doe'), isTrue);
    });
  });

  testWidgets('RECON UI renders home screen', (tester) async {
    await tester.pumpWidget(const ReconApp());
    expect(find.text('RECON'), findsOneWidget);
    expect(find.text('SCAN'), findsOneWidget);
    expect(find.text('INTEGRATED GITHUB REPOSITORIES (7)'), findsOneWidget);
  });
}
