import 'package:flutter_test/flutter_test.dart';
import 'package:gossiplog/features/photobooth/strip_share.dart';

void main() {
  group('shareOrDownload: 공유 시트를 먼저 쓰고 안 되면 내려받는다', () {
    late List<String> log;
    setUp(() => log = []);

    void download() => log.add('download');

    test('파일 공유가 되면 공유 시트만 연다', () async {
      final out = await shareOrDownload(
        canShare: () => true,
        share: () async => log.add('share'),
        download: download,
      );
      expect(out, SaveOutcome.shared);
      expect(log, ['share']);
    });

    test('공유를 부르는 일은 await 전에 동기로 일어난다(Safari 사용자 제스처 유지)', () {
      shareOrDownload(
        canShare: () => true,
        share: () {
          log.add('share');
          return Future.value();
        },
        download: download,
      );
      expect(log, ['share']);
    });

    test('파일 공유를 못 하면 내려받는다', () async {
      final out = await shareOrDownload(
        canShare: () => false,
        share: () async => log.add('share'),
        download: download,
      );
      expect(out, SaveOutcome.downloaded);
      expect(log, ['download']);
    });

    test('canShare를 확인하다 던지면(구형 브라우저) 내려받는다', () async {
      final out = await shareOrDownload(
        canShare: () => throw UnsupportedError('no canShare'),
        share: () async => log.add('share'),
        download: download,
      );
      expect(out, SaveOutcome.downloaded);
      expect(log, ['download']);
    });

    test('사용자가 공유 시트를 닫거나 공유가 실패하면 실패로 끝내지 않고 내려받는다', () async {
      for (final error in ['AbortError', 'NotAllowedError', 'DataError']) {
        log.clear();
        final out = await shareOrDownload(
          canShare: () => true,
          share: () async => throw StateError(error),
          download: download,
        );
        expect(out, SaveOutcome.downloaded, reason: error);
        expect(log, ['download']);
      }
    });

    test('내려받기마저 실패하면 오류를 넘겨 저장 실패로 안내하게 한다', () async {
      expect(
        shareOrDownload(
          canShare: () => false,
          share: () async {},
          download: () => throw StateError('blocked'),
        ),
        throwsStateError,
      );
    });
  });
}
