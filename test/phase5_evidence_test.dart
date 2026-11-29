import 'package:evora_workers/domain/enums/worker_enums.dart';
import 'package:evora_workers/domain/models/task_evidence.dart';
import 'package:evora_workers/domain/models/worker_profile.dart';
import 'package:evora_workers/features/auth/providers/auth_provider.dart';
import 'package:evora_workers/features/auth/services/mock_auth_service.dart';
import 'package:evora_workers/features/tasks/providers/task_providers.dart';
import 'package:evora_workers/features/tasks/screens/task_detail_screen.dart';
import 'package:evora_workers/features/tasks/services/mock_task_service.dart';
import 'package:evora_workers/features/tasks/widgets/task_completion_sheet.dart';
import 'package:evora_workers/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  const testWorker = WorkerProfile(
    uid: 'mock-worker-rajesh-001',
    tenantId: 'tenant_dehradun_01',
    employeeCode: 'EVR-SWM-4091',
    displayName: 'Rajesh Kumar',
    phoneNumber: '+919999999999',
    departmentId: 'dept-swm',
    departmentName: 'Solid Waste Management',
    teamId: 'crew-alpha-12',
    teamName: 'Doon Valley Sanitation Crew',
    authorizedServiceAreaIds: ['ward-12', 'ward-13', 'ward-14'],
    isActive: true,
  );

  Widget buildTestApp({
    required Widget child,
    List<dynamic> overrides = const [],
    Locale locale = const Locale('en'),
  }) {
    return ProviderScope(
      overrides: [
        ...overrides,
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [
          Locale('en'),
          Locale('hi'),
        ],
        home: child,
      ),
    );
  }

  group('Phase 5: Evidence Models & Checklist Satisfaction', () {
    test('TaskEvidence model serializes and deserializes correctly', () {
      final now = DateTime.now();
      final evidence = TaskEvidence(
        id: 'ev_001',
        taskId: 'task_swm_001',
        tenantId: 'tenant_dehradun_01',
        kind: EvidenceKind.afterPhoto,
        status: EvidenceStatus.uploaded,
        mimeType: 'image/jpeg',
        sizeBytes: 250000,
        storagePath: 'https://res.cloudinary.com/ztamooew/image/upload/sample.jpg',
        capturedLatitude: 30.3165,
        capturedLongitude: 78.0322,
        capturedByUid: 'mock-worker-rajesh-001',
        capturedAt: now,
      );

      final json = evidence.toJson();
      expect(json['id'], 'ev_001');
      expect(json['kind'], 'after_photo');
      expect(json['status'], 'uploaded');
      expect(json['sizeBytes'], 250000);
      expect(json['storagePath'], contains('cloudinary.com'));

      final reconstructed = TaskEvidence.fromJson(json);
      expect(reconstructed.id, evidence.id);
      expect(reconstructed.kind, EvidenceKind.afterPhoto);
      expect(reconstructed.status, EvidenceStatus.uploaded);
      expect(reconstructed.sizeBytes, 250000);
      expect(reconstructed.capturedLatitude, 30.3165);
    });

    test('ChecklistResponse correctly enforces satisfaction rules per WRK-EV-04', () {
      // 1. Required item completed -> satisfied
      const itemCompleted = ChecklistResponse(
        itemId: 'item_1',
        label: 'Clear ground debris',
        isRequired: true,
        isCompleted: true,
      );
      expect(itemCompleted.isSatisfied, isTrue);

      // 2. Required item not completed and not N/A -> NOT satisfied
      const itemPending = ChecklistResponse(
        itemId: 'item_2',
        label: 'Disinfect site',
        isRequired: true,
        isCompleted: false,
      );
      expect(itemPending.isSatisfied, isFalse);

      // 3. Required item marked N/A with valid reason -> satisfied
      const itemNaWithReason = ChecklistResponse(
        itemId: 'item_3',
        label: 'Spray lime powder',
        isRequired: true,
        isCompleted: false,
        isNotApplicable: true,
        notApplicableReason: 'Heavy rain forecasted; lime applied directly on soil',
      );
      expect(itemNaWithReason.isSatisfied, isTrue);

      // 4. Required item marked N/A without reason -> NOT satisfied
      const itemNaWithoutReason = ChecklistResponse(
        itemId: 'item_4',
        label: 'Spray lime powder',
        isRequired: true,
        isCompleted: false,
        isNotApplicable: true,
        notApplicableReason: '  ',
      );
      expect(itemNaWithoutReason.isSatisfied, isFalse);
    });

    test('MockTaskService.submitTaskCompletion updates status to submittedForReview', () async {
      final mockService = MockTaskService(simulateDelay: false);
      const taskId = 'task_swm_001';

      // Accept and start task first
      await mockService.acceptTask(
        tenantId: 'tenant_dehradun_01',
        taskId: taskId,
        workerUid: testWorker.uid,
      );
      await mockService.startTask(
        tenantId: 'tenant_dehradun_01',
        taskId: taskId,
        workerUid: testWorker.uid,
      );

      final beforeTask = await mockService.getTaskById(
        tenantId: 'tenant_dehradun_01',
        taskId: taskId,
      );
      expect(beforeTask?.status, TaskStatus.inProgress);

      final updatedTask = await mockService.submitTaskCompletion(
        tenantId: 'tenant_dehradun_01',
        taskId: taskId,
        workerUid: testWorker.uid,
        completionNote: 'Waste completely removed and disposed at Kargi processing center.',
        evidence: [
          TaskEvidence(
            id: 'ev_test_after',
            taskId: taskId,
            tenantId: 'tenant_dehradun_01',
            kind: EvidenceKind.afterPhoto,
            status: EvidenceStatus.uploaded,
            mimeType: 'image/jpeg',
            sizeBytes: 200000,
            storagePath: 'https://res.cloudinary.com/ztamooew/image/upload/resolved.jpg',
            capturedByUid: testWorker.uid,
            capturedAt: DateTime.now(),
          ),
        ],
        checklistResponses: [
          const ChecklistResponse(
            itemId: 'swm_clear_ground',
            label: 'Cleared all overflowing waste',
            isCompleted: true,
          ),
        ],
      );

      expect(updatedTask.status, TaskStatus.submittedForReview);
      expect(updatedTask.version, greaterThan(beforeTask!.version));
    });
  });

  group('Phase 5: TaskDetailScreen Completion Action & Sheet UI', () {
    testWidgets('renders "Complete & Submit Work" button when task is inProgress', (tester) async {
      final mockService = MockTaskService(simulateDelay: false);
      final authNotifier = AuthNotifier(MockAuthService());
      authNotifier.setAuthenticatedWorker(testWorker);
      const taskId = 'task_swm_001';

      // Transition to inProgress
      await mockService.acceptTask(
        tenantId: 'tenant_dehradun_01',
        taskId: taskId,
        workerUid: testWorker.uid,
      );
      await mockService.startTask(
        tenantId: 'tenant_dehradun_01',
        taskId: taskId,
        workerUid: testWorker.uid,
      );

      await tester.pumpWidget(
        buildTestApp(
          overrides: [
            taskRepositoryProvider.overrideWithValue(mockService),
            authNotifierProvider.overrideWith((ref) => authNotifier),
          ],
          child: const TaskDetailScreen(taskId: taskId),
        ),
      );

      await tester.pumpAndSettle();

      // Verify the Complete & Submit Work button is visible
      expect(find.byKey(const Key('btn_complete_task_detail')), findsOneWidget);
      expect(find.text('Complete & Submit Work'), findsOneWidget);

      // Verify Pause and Report Blocker are also available
      expect(find.byKey(const Key('btn_pause_work_detail')), findsOneWidget);
      expect(find.byKey(const Key('btn_block_task_detail')), findsOneWidget);
    });

    testWidgets('tapping "Complete & Submit Work" displays TaskCompletionSheet', (tester) async {
      final mockService = MockTaskService(simulateDelay: false);
      final authNotifier = AuthNotifier(MockAuthService());
      authNotifier.setAuthenticatedWorker(testWorker);
      const taskId = 'task_swm_001';

      await mockService.acceptTask(
        tenantId: 'tenant_dehradun_01',
        taskId: taskId,
        workerUid: testWorker.uid,
      );
      await mockService.startTask(
        tenantId: 'tenant_dehradun_01',
        taskId: taskId,
        workerUid: testWorker.uid,
      );

      await tester.pumpWidget(
        buildTestApp(
          overrides: [
            taskRepositoryProvider.overrideWithValue(mockService),
            authNotifierProvider.overrideWith((ref) => authNotifier),
          ],
          child: const TaskDetailScreen(taskId: taskId),
        ),
      );

      await tester.pumpAndSettle();

      // Tap Complete & Submit Work
      await tester.tap(find.byKey(const Key('btn_complete_task_detail')));
      await tester.pumpAndSettle();

      // Verify completion sheet opened
      expect(find.byType(TaskCompletionSheet), findsOneWidget);
      expect(find.text('Complete & Submit Work'), findsNWidgets(2)); // Header + button
      expect(find.byKey(const Key('tile_after_photo')), findsOneWidget);
      expect(find.byKey(const Key('tile_before_photo')), findsOneWidget);

      // Scroll inside the sheet to reveal operational note and submit button
      await tester.drag(find.byType(ListView).last, const Offset(0, -300));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('input_completion_note')), findsOneWidget);
      expect(find.byKey(const Key('btn_submit_completion')), findsOneWidget);
    });
  });
}
