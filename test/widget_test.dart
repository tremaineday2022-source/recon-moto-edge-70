import 'package:flutter_test/flutter_test.dart';
import 'package:recon_android/engine/http_utils.dart';
import 'package:recon_android/engine/platforms.dart';
import 'package:recon_android/engine/recon_engine.dart';
import 'package:recon_android/main.dart';

void main() {
  group('Hashing helpers (MD5 & SHA-256)', () {
    test('matches standard digest vectors', () {
      expect(computeMd5Hex(''), 'd41d8cd98f00b204e9800998ecf8427e');
      expect(computeMd5Hex('abc'), '900150983cd24fb0d6963f7d28e17f72');
      expect(
        computeMd5Hex('myemailaddress@example.com'),
        '0bc83cb571cd1c50ba6f3e8a78ef1346',
      );
      expect(
        computeSha256Hex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });
  });

  group('Target validation & 6-type input detection', () {
    test('accepts valid targets', () {
      expect(validateTarget('johndoe'), isNull);
      expect(validateTarget('john_doe.99'), isNull);
      expect(validateTarget('user@example.com'), isNull);
      expect(validateTarget('example.com'), isNull);
      expect(validateTarget('https://github.com/octocat'), isNull);
      expect(validateTarget('1.1.1.1'), isNull);
      expect(validateTarget('+1 555-123-4567'), isNull);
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

    test('detects all 6 input types accurately', () {
      expect(detectInputType('alice@example.com'), 'email');
      expect(detectInputType('+1 555-123-4567'), 'phone');
      expect(detectInputType('https://example.com'), 'url');
      expect(detectInputType('192.168.1.1'), 'ip');
      expect(detectInputType('github.com'), 'domain');
      expect(detectInputType('octocat'), 'username');
    });
  });

  group('Engine helpers & multi-engine deduplication', () {
    test('has all 54 built-in platforms, 3 email platforms, and 7 repos', () {
      expect(builtinPlatforms.length, 54);
      expect(emailPlatforms.length, 3);
      expect(reconGitHubRepos.length, 7);
    });

    test('extractNested and extractByPathList handle maps and list indices', () {
      final sample = {
        'entry': [
          {'displayName': 'Jane Doe'},
        ],
        'data': {'total_karma': 420},
      };
      expect(extractNested(sample, 'entry.0.displayName'), 'Jane Doe');
      expect(extractNested(sample, 'data.total_karma'), 420);
      expect(extractByPathList(sample, ['entry', 0, 'displayName']), 'Jane Doe');
      expect(extractNested(sample, 'entry.5.displayName'), isNull);
    });

    test('deduplicateResults boosts multi-engine matches up to 99 and merges info', () {
      final results = [
        ScanResult(
          platform: 'GitHub',
          category: 'Developer',
          profileUrl: 'https://github.com/octocat',
          exists: true,
          confidence: 85,
          source: 'recon',
          info: {'login': 'octocat'},
        ),
        ScanResult(
          platform: 'github',
          category: 'Sherlock',
          profileUrl: 'https://github.com/octocat',
          exists: true,
          confidence: 76,
          source: 'sherlock',
        ),
        ScanResult(
          platform: 'GitHub',
          category: 'Maigret',
          profileUrl: 'https://github.com/octocat',
          exists: true,
          confidence: 80,
          source: 'maigret',
          info: {'rank': 50},
        ),
      ];
      final deduped = deduplicateResults(results);
      expect(deduped.length, 1);
      expect(deduped.first.confidence, 99);
      expect(deduped.first.source, 'recon+sherlock+maigret');
      expect(deduped.first.info['login'], 'octocat');
      expect(deduped.first.info['rank'], 50);
    });

    test('generateVariants creates expected patterns', () {
      final v = generateVariants('john_doe99');
      expect(v, isNotEmpty);
      expect(v.contains('johndoe99'), isTrue);
      expect(v.contains('john_doe'), isTrue);
    });
  });

  testWidgets('RECON v2.0 UI renders all 6 native engines', (tester) async {
    await tester.pumpWidget(const ReconApp());
    expect(find.text('RECON'), findsOneWidget);
    expect(find.text('v2.0 FULL NATIVE'), findsOneWidget);
    expect(find.text('SCAN'), findsOneWidget);
    expect(find.text('ALL 6 NATIVE ON-DEVICE ENGINES'), findsOneWidget);
  });
}
