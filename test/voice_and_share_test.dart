import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaizen/screens/chat_screen.dart';
import 'package:kaizen/services/recommendation_gate.dart';
import 'package:kaizen/services/shortlist_generator.dart';
import 'package:kaizen/services/voice_input.dart';
import 'package:kaizen/widgets/shortlist_estimate_widget.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class FakeVoiceInput implements VoiceInput {
  FakeVoiceInput({this.available = true});

  final bool available;
  int startCalls = 0;
  int stopCalls = 0;
  void Function(String words)? onWords;
  void Function()? onDone;

  @override
  Future<bool> initialize() async => available;

  @override
  Future<void> start({
    required void Function(String words) onWords,
    required void Function() onDone,
  }) async {
    startCalls++;
    this.onWords = onWords;
    this.onDone = onDone;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    onDone?.call();
  }
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  group('Voice input in the composer', () {
    testWidgets('spoken words fill the composer for review before sending', (
      tester,
    ) async {
      final voice = FakeVoiceInput();
      await tester.pumpWidget(
        MaterialApp(home: ChatScreen(voiceInput: voice)),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Hi.');
      await tester.tap(find.byKey(const Key('mic_button')));
      await tester.pump();

      expect(voice.startCalls, 1);
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);

      voice.onWords!('a marketplace app');
      await tester.pump();
      voice.onWords!('a marketplace app for students');
      await tester.pump();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'Hi. a marketplace app for students');

      // Speech ends on its own after a pause.
      voice.onDone!();
      await tester.pump();
      expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
    });

    testWidgets('tapping the mic while listening stops it', (tester) async {
      final voice = FakeVoiceInput();
      await tester.pumpWidget(
        MaterialApp(home: ChatScreen(voiceInput: voice)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('mic_button')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('mic_button')));
      await tester.pump();

      expect(voice.stopCalls, 1);
      expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
    });

    testWidgets('says so plainly when speech recognition is unavailable', (
      tester,
    ) async {
      final voice = FakeVoiceInput(available: false);
      await tester.pumpWidget(
        MaterialApp(home: ChatScreen(voiceInput: voice)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('mic_button')));
      await tester.pump();

      expect(voice.startCalls, 0);
      expect(find.byKey(const Key('voice_unavailable_snackbar')),
          findsOneWidget);
    });
  });

  testWidgets('says when it is in offline mode without a Groq key', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ChatScreen(voiceInput: FakeVoiceInput())),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('offline_mode_notice')), findsOneWidget);
  });

  group('Sharing the chosen stack', () {
    const shortlist = ShortlistResult(
      gate: GateResult(verdict: GateVerdict.enough),
      recommendations: [
        ToolRecommendation(
          name: 'Supabase',
          category: 'Backend',
          rationale: 'Postgres database with auth',
          tradeoff: 'Requires SQL knowledge',
        ),
        ToolRecommendation(
          name: 'Sentry',
          category: 'Monitoring',
          rationale: 'Error tracking',
          tradeoff: 'Quota limits on free tier',
        ),
      ],
    );

    testWidgets('share button appears only once a tool is marked', (
      tester,
    ) async {
      final shared = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ShortlistEstimateWidget(
                shortlist: shortlist,
                projectTitle: 'Study Buddy',
                onShareSummary: (summary) async => shared.add(summary),
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('share_stack_button')), findsNothing);

      // Mark in reverse order; the summary keeps the shortlist's order.
      await tester.tap(find.byKey(const Key('tool_checkbox_Sentry')));
      await tester.tap(find.byKey(const Key('tool_checkbox_Supabase')));
      await tester.pump();

      await tester.ensureVisible(find.byKey(const Key('share_stack_button')));
      await tester.tap(find.byKey(const Key('share_stack_button')));
      await tester.pump();

      expect(shared, hasLength(1));
      final summary = shared.single;
      expect(summary, startsWith('Study Buddy: starter stack from Kaizen'));
      expect(summary.indexOf('Supabase'), lessThan(summary.indexOf('Sentry')));
      expect(summary, contains('not live quotes'));
    });

    testWidgets('no share button when no share handler is given', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ShortlistEstimateWidget(shortlist: shortlist),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('tool_checkbox_Supabase')));
      await tester.pump();

      expect(find.byKey(const Key('share_stack_button')), findsNothing);
    });
  });
}
