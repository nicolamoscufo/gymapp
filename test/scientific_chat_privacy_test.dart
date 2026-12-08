import 'package:flutter_test/flutter_test.dart';
import 'package:gymapp/ai_coach/chat_conversation.dart';
import 'package:gymapp/ai_coach/ai_coach_models.dart';
import 'package:gymapp/ai_coach/exercise_catalog_retriever.dart';
import 'package:gymapp/ai_coach/local_ai_coach_service.dart';
import 'package:gymapp/ai_coach/local_llm_engine.dart';

ChatMessage m(String role, String content) => ChatMessage(role: role, content: content);

class RecordingEngine extends HeuristicLocalLlmEngine {
  int calls = 0;
  List<ChatMessage> received = [];
  String? prompt;

  @override
  Future<String> generateChatText({
    required String systemPrompt,
    required List<ChatMessage> messages,
    List<AiCoachImageInput> newImages = const [],
  }) async {
    calls++;
    received = List.of(messages);
    prompt = systemPrompt;
    return 'test response';
  }
}

void main() {
  test('ordinary Coach engine receives no persisted scientific turn', () async {
    final engine = RecordingEngine();
    final service = LocalAiCoachService(engine:engine,
      exerciseCatalogRetriever:ExerciseCatalogRetriever(catalogLoader:() async => []));
    final answer=await service.generateChatResponse(history:[],schedules:[],messages:[
      m('user','ordinary question'), m('assistant','ordinary response'),
      m('user','/science PRIVATE_QUERY'),m('assistant','PRIVATE_RESULT'),
      m('user','normal follow-up'),
    ]);
    expect(answer,'test response');
    expect(engine.calls,1);
    expect(engine.received.map((x)=>x.content),
      ['ordinary question','ordinary response','normal follow-up']);
    expect(engine.prompt,isNot(contains('PRIVATE_')));
  });

  test('reserved command cannot reach ordinary engine directly', () async {
    final engine = RecordingEngine();
    final service = LocalAiCoachService(engine:engine);
    final answer=await service.generateChatResponse(history:[],schedules:[],
      messages:[m('user','/science private')]);
    expect(engine.calls,0);
    expect(answer,contains('consultazione locale'));
  });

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
