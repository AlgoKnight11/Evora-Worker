import 'package:evora_workers/domain/enums/worker_enums.dart';
import 'package:evora_workers/domain/models/worker_profile.dart';
import 'package:evora_workers/domain/models/worker_task.dart';
import 'package:evora_workers/features/auth/providers/auth_provider.dart';
import 'package:evora_workers/features/auth/services/mock_auth_service.dart';
import 'package:evora_workers/features/overview/screens/overview_screen.dart';
import 'package:evora_workers/features/tasks/providers/task_providers.dart';
import 'package:evora_workers/features/tasks/screens/task_detail_screen.dart';
import 'package:evora_workers/features/tasks/services/mock_task_service.dart';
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
    role: StaffRole.fieldWorker,
    departmentId: 'dept-swm',
    departmentName: 'Solid Waste Management',
    teamId: 'crew-alpha-12',
    teamName: 'Doon Valley Sanitation Crew',
    authorizedServiceAreaIds: ['ward-12', 'ward-13', 'ward-14'],
    isActive: true,
  );

  const testSupervisor = WorkerProfile(
    uid: 'mock-supervisor-bhavya-001',
    tenantId: 'tenant_dehradun_01',
    employeeCode: 'EVR-SUP-1001',
    displayName: 'Bhavya Pandey',
    phoneNumber: '+919412000001',
    email: 'bhavyapandey22995@gmail.com',
    role: StaffRole.supervisor,
    departmentId: '',
    departmentName: 'Municipal Inspectorate',
    teamId: 'zone-dehradun-hq',
    teamName: 'Dehradun Ward Inspectorate',
    authorizedServiceAreaIds: ['dehradun-central', 'rajpur-road'],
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

  group('Supervisor Review & Approval Workflow Tests', () {
    test('WorkerTask correctly serializes and deserializes review fields', () {
      final now = DateTime.now();
      final task = WorkerTask(
        id: 'task_rev_001',
        tenantId: 'tenant_dehradun_01',
        sourceType: SourceType.civicFlowCase,
        status: TaskStatus.submittedForReview,
        priority: TaskPriority.p2,
        title: 'Clear Drainage Clog',
        instructions: 'Clear plastic waste from storm drain',
        departmentId: 'dept_sanitation',
        wardId: 'ward_4',
        categoryId: 'drainage',
        assignedByUid: 'citizen_001',
        assignedAt: now,
        dueAt: now.add(const Duration(hours: 12)),
        updatedAt: now,
        location: const TaskLocation(
          latitude: 30.3165,
          longitude: 78.0322,
          addressSummary: 'Rajpur Road, Dehradun',
          wardId: 'ward_4',
        ),
        completionNote: 'Removed 2 bags of plastic debris. Flow fully restored.',
        submittedAt: now,
        afterPhotoUrl: 'https://res.cloudinary.com/ztamooew/image/upload/drain_after.jpg',
        resolutionEvidenceUrls: const ['https://res.cloudinary.com/ztamooew/image/upload/drain_after.jpg'],
        evidenceCount: 1,
        checklistCompletedCount: 3,
        approvedAt: now.add(const Duration(minutes: 30)),
        approvedByUid: 'supervisor_sharma_01',
        approvalNote: 'Inspected on-site. Drain clean and clear.',
        reworkReason: 'Need side grate repainting',
        returnedAt: now.add(const Duration(minutes: 40)),
        returnedByUid: 'supervisor_sharma_01',
      );

      final json = task.toJson();
      expect(json['completionNote'], 'Removed 2 bags of plastic debris. Flow fully restored.');
      expect(json['afterPhotoUrl'], contains('drain_after.jpg'));
      expect(json['evidenceCount'], 1);
      expect(json['checklistCompletedCount'], 3);
      expect(json['approvedByUid'], 'supervisor_sharma_01');
      expect(json['approvalNote'], 'Inspected on-site. Drain clean and clear.');
      expect(json['reworkReason'], 'Need side grate repainting');
      expect(json['returnedByUid'], 'supervisor_sharma_01');

      final reconstructed = WorkerTask.fromJson(json);
      expect(reconstructed.id, task.id);
      expect(reconstructed.completionNote, task.completionNote);
      expect(reconstructed.afterPhotoUrl, task.afterPhotoUrl);
      expect(reconstructed.evidenceCount, 1);
      expect(reconstructed.checklistCompletedCount, 3);
      expect(reconstructed.approvedByUid, 'supervisor_sharma_01');
      expect(reconstructed.approvalNote, 'Inspected on-site. Drain clean and clear.');
      expect(reconstructed.reworkReason, 'Need side grate repainting');
      expect(reconstructed.returnedByUid, 'supervisor_sharma_01');
    });

    test('MockTaskService.approveTask moves status to approved with metadata', () async {
      final mockService = MockTaskService(simulateDelay: false);
      const tenantId = 'tenant_dehradun_01';
      const taskId = 'task_swm_001';

      final approved = await mockService.approveTask(
        tenantId: tenantId,
        taskId: taskId,
        supervisorUid: 'sup_007',
        approvalNote: 'Verified clean and safe.',
      );

      expect(approved.status, TaskStatus.approved);
      expect(approved.approvedByUid, 'sup_007');
      expect(approved.approvalNote, 'Verified clean and safe.');
      expect(approved.approvedAt, isNotNull);

      // Verify persistence in task list
      final fetched = await mockService.getTaskById(tenantId: tenantId, taskId: taskId);
      expect(fetched?.status, TaskStatus.approved);
      expect(fetched?.approvedByUid, 'sup_007');
    });

    test('MockTaskService.returnTaskForRework moves status to returned with reason', () async {
      final mockService = MockTaskService(simulateDelay: false);
      const tenantId = 'tenant_dehradun_01';
      const taskId = 'task_swm_002';

      final returned = await mockService.returnTaskForRework(
        tenantId: tenantId,
        taskId: taskId,
        supervisorUid: 'sup_007',
        reworkReason: 'Debris left around collection bin.',
      );

      expect(returned.status, TaskStatus.returned);
      expect(returned.returnedByUid, 'sup_007');
      expect(returned.reworkReason, 'Debris left around collection bin.');
      expect(returned.returnedAt, isNotNull);

      // Verify persistence
      final fetched = await mockService.getTaskById(tenantId: tenantId, taskId: taskId);
      expect(fetched?.status, TaskStatus.returned);
      expect(fetched?.reworkReason, 'Debris left around collection bin.');
    });

    testWidgets('TaskDetailScreen shows Supervisor Review Desk and action buttons for Supervisor when submittedForReview',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockService = MockTaskService(simulateDelay: false);
      final authNotifier = AuthNotifier(MockAuthService());
      authNotifier.setAuthenticatedWorker(testSupervisor);

      // Retrieve existing task and set it to submittedForReview
      final original = await mockService.getTaskById(
        tenantId: 'tenant_dehradun_01',
        taskId: 'task_swm_001',
      );
      expect(original, isNotNull);

      final reviewTask = original!.copyWith(
        status: TaskStatus.submittedForReview,
        completionNote: 'All garbage lifted and disinfected.',
        afterPhotoUrl: 'https://res.cloudinary.com/ztamooew/image/upload/sample.jpg',
        submittedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        buildTestApp(
          overrides: [
            taskRepositoryProvider.overrideWithValue(mockService),
            taskDetailProvider('task_swm_001').overrideWith((ref) => reviewTask),
            authNotifierProvider.overrideWith((ref) => authNotifier),
          ],
          child: const TaskDetailScreen(taskId: 'task_swm_001'),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Supervisor Verification Desk card
      expect(find.byKey(const Key('card_supervisor_review')), findsOneWidget);
      expect(find.text('Supervisor Verification Desk'), findsOneWidget);
      expect(find.text('All garbage lifted and disinfected.'), findsOneWidget);

      // Verify Bottom Action Bar buttons
      expect(find.byKey(const Key('btn_approve_task_detail')), findsOneWidget);
      expect(find.byKey(const Key('btn_request_rework_detail')), findsOneWidget);
      expect(find.text('Approve & Close'), findsOneWidget);
      expect(find.text('Rework'), findsOneWidget);
    });

    testWidgets('TaskDetailScreen hides Supervisor approval buttons from Field Worker when submittedForReview',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockService = MockTaskService(simulateDelay: false);
      final authNotifier = AuthNotifier(MockAuthService());
      authNotifier.setAuthenticatedWorker(testWorker);

      final original = await mockService.getTaskById(
        tenantId: 'tenant_dehradun_01',
        taskId: 'task_swm_001',
      );
      final reviewTask = original!.copyWith(
        status: TaskStatus.submittedForReview,
        completionNote: 'All garbage lifted and disinfected.',
        submittedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        buildTestApp(
          overrides: [
            taskRepositoryProvider.overrideWithValue(mockService),
            taskDetailProvider('task_swm_001').overrideWith((ref) => reviewTask),
            authNotifierProvider.overrideWith((ref) => authNotifier),
          ],
          child: const TaskDetailScreen(taskId: 'task_swm_001'),
        ),
      );

      await tester.pumpAndSettle();

      // Field worker must NOT see supervisor approval or rework action buttons
      expect(find.byKey(const Key('btn_approve_task_detail')), findsNothing);
      expect(find.byKey(const Key('btn_request_rework_detail')), findsNothing);
      expect(find.byKey(const Key('card_supervisor_review')), findsNothing);

      // Sees read-only worker status instead
      expect(find.byKey(const Key('card_worker_submitted_evidence')), findsOneWidget);
      expect(find.byKey(const Key('banner_worker_awaiting_review')), findsOneWidget);
    });

    testWidgets('TaskDetailScreen hides Field Worker labor buttons for Supervisor on inProgress task',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockService = MockTaskService(simulateDelay: false);
      final authNotifier = AuthNotifier(MockAuthService());
      authNotifier.setAuthenticatedWorker(testSupervisor);

      final original = await mockService.getTaskById(
        tenantId: 'tenant_dehradun_01',
        taskId: 'task_swm_004',
      );
      final inProgressTask = original!.copyWith(status: TaskStatus.inProgress);

      await tester.pumpWidget(
        buildTestApp(
          overrides: [
            taskRepositoryProvider.overrideWithValue(mockService),
            taskDetailProvider('task_swm_004').overrideWith((ref) => inProgressTask),
            authNotifierProvider.overrideWith((ref) => authNotifier),
          ],
          child: const TaskDetailScreen(taskId: 'task_swm_004'),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(const Key('btn_complete_task_detail')), findsNothing);
      expect(find.byKey(const Key('btn_pause_work_detail')), findsNothing);
      expect(find.byKey(const Key('btn_request_help_detail')), findsNothing);
      expect(find.byKey(const Key('banner_supervisor_oversight_bar')), findsOneWidget);
    });

    testWidgets('OverviewScreen displays Supervisor Verification queue and hides worker duty switch for Supervisor',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockService = MockTaskService(simulateDelay: false);
      final authNotifier = AuthNotifier(MockAuthService());
      authNotifier.setAuthenticatedWorker(testSupervisor);

      await tester.pumpWidget(
        buildTestApp(
          overrides: [
            taskRepositoryProvider.overrideWithValue(mockService),
            authNotifierProvider.overrideWith((ref) => authNotifier),
          ],
          child: const OverviewScreen(),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Bhavya Pandey'), findsOneWidget);
      expect(find.text('SUPERVISOR'), findsOneWidget);
      expect(find.text('Pending Review'), findsOneWidget);
      expect(find.byKey(const Key('section_supervisor_pending_reviews')), findsOneWidget);
      expect(find.text('On Duty'), findsNothing);
      expect(find.text('Off Duty'), findsNothing);
    });

    testWidgets('TaskDetailScreen shows Rework Banner when task is returned',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockService = MockTaskService(simulateDelay: false);
      final authNotifier = AuthNotifier(MockAuthService());
      authNotifier.setAuthenticatedWorker(testWorker);

      final original = await mockService.getTaskById(
        tenantId: 'tenant_dehradun_01',
        taskId: 'task_swm_001',
      );
      final returnedTask = original!.copyWith(
        status: TaskStatus.returned,
        reworkReason: 'Sweep pavement edges thoroughly.',
        returnedAt: DateTime.now(),
        returnedByUid: 'supervisor_raj',
      );

      await tester.pumpWidget(
        buildTestApp(
          overrides: [
            taskRepositoryProvider.overrideWithValue(mockService),
            taskDetailProvider('task_swm_001').overrideWith((ref) => returnedTask),
            authNotifierProvider.overrideWith((ref) => authNotifier),
          ],
          child: const TaskDetailScreen(taskId: 'task_swm_001'),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Rework Banner
      expect(find.byKey(const Key('banner_task_returned_rework')), findsOneWidget);
      expect(find.text('Rework Requested by Supervisor'), findsOneWidget);
      expect(find.text('Sweep pavement edges thoroughly.'), findsOneWidget);

      // Verify Resume Work on Rework button
      expect(find.byKey(const Key('btn_resume_rework_detail')), findsOneWidget);
      expect(find.text('Resume Work on Rework'), findsOneWidget);
    });

    testWidgets('TaskDetailScreen shows Approved Banner when task is approved',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockService = MockTaskService(simulateDelay: false);
      final authNotifier = AuthNotifier(MockAuthService());
      authNotifier.setAuthenticatedWorker(testWorker);

      final original = await mockService.getTaskById(
        tenantId: 'tenant_dehradun_01',
        taskId: 'task_swm_001',
      );
      final approvedTask = original!.copyWith(
        status: TaskStatus.approved,
        approvalNote: 'Verified compliant with municipal standards.',
        approvedAt: DateTime.now(),
        approvedByUid: 'supervisor_raj',
      );

      await tester.pumpWidget(
        buildTestApp(
          overrides: [
            taskRepositoryProvider.overrideWithValue(mockService),
            taskDetailProvider('task_swm_001').overrideWith((ref) => approvedTask),
            authNotifierProvider.overrideWith((ref) => authNotifier),
          ],
          child: const TaskDetailScreen(taskId: 'task_swm_001'),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Approved Banner
      expect(find.byKey(const Key('banner_task_approved')), findsOneWidget);
      expect(find.text('Resolution Verified & Approved'), findsOneWidget);
      expect(find.text('Verified compliant with municipal standards.'), findsOneWidget);
      expect(find.text('Grievance Resolved • Approved by Supervisor'), findsOneWidget);
    });
  });
}
