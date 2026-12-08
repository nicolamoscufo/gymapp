import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/ai_coach/chat_conversation.dart';

ChatMessage m(String role, String content) => ChatMessage(role: role, content: content);

void main() {
  test('legacy scientific results and prompts never enter ordinary continuity', () {
    final history = [
      m('user','ordinary question'), m('assistant','ordinary response'),
      m('user',' /science recovery_review '),
      m('assistant','private symptom and recovery report'),
      m('assistant','private follow-up tool output'),
      m('user','normal follow-up'), m('assistant','normal result'),
    ];
    expect(ordinaryChatMessages(history).map((x)=>x.content), [
      'ordinary question','ordinary response','normal follow-up','normal result',
    ]);
    expect(history,hasLength(7));
  });

  test('unanswered or consecutive scientific commands do not remove next normal turn', () {
    final history = [
      m('user','/science'), m('user','/science specialization'),
      m('assistant','private'), m('user',''), m('assistant','image reply'),
    ];
    expect(ordinaryChatMessages(history).map((x)=>x.content),['','image reply']);
  });

  test('command is exact and normal text containing science stays ordinary', () {
    expect(isScientificPreviewQuery('/science'),isTrue);
    expect(isScientificPreviewQuery('/science chest'),isTrue);
    expect(isScientificPreviewQuery('/sciencefiction'),isFalse);
    expect(isScientificPreviewQuery('What is /science?'),isFalse);
  });
}
