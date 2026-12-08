import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('只在请求已开始且还没有首 token 时标记等待', () {
    final transcript = ChatTranscript();
    final now = DateTime(2026, 12, 8);
    expect(transcript.waitingForFirstToken, isFalse);
    transcript.apply(TurnStartedEvent(1, now, const {}, turn: 1));
    expect(transcript.waitingForFirstToken, isFalse);
    transcript.apply(
      const AssistantStreamStarted(
        'attempt-1',
        0,
        turn: 1,
        step: 1,
        startedAfterSeq: 1,
      ),
    );
    expect(transcript.waitingForFirstToken, isTrue);
    transcript.apply(
      AssistantChunkEvent(
        'attempt-1',
        1,
        index: 0,
        time: now,
        chunk: const ReasoningDeltaChunk(0, '开始思考'),
      ),
    );
    expect(transcript.waitingForFirstToken, isFalse);
    transcript.apply(const SessionStatusEvent('s1', false));
    expect(transcript.waitingForFirstToken, isFalse);
  });
}
