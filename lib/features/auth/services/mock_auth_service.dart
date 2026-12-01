import 'dart:async';
import '../../../domain/enums/worker_enums.dart';
import '../../../domain/models/worker_profile.dart';
import '../../../domain/repositories/auth_repository.dart';
import 'firebase_auth_service.dart';

/// Mock authentication service for tests and offline development.
class MockAuthService implements AuthRepository {
  final bool simulateDelay;
  WorkerProfile? _currentProfile;
  final StreamController<WorkerProfile?> _profileController =
      StreamController<WorkerProfile?>.broadcast();

  MockAuthService({this.simulateDelay = false});

  static const String _defaultTenant = 'tenant_dehradun_01';

  // Pre-configured provisioned field workers (phone-based)
  static final Map<String, WorkerProfile> mockDirectory = {
    '+919999999999': const WorkerProfile(
      uid: 'mock-worker-rajesh-001',
      tenantId: _defaultTenant,
      employeeCode: 'EVR-SWM-4091',
      displayName: 'Rajesh Kumar',
      phoneNumber: '+919999999999',
      role: StaffRole.fieldWorker,
      departmentId: 'dept-swm',
      departmentName: 'Solid Waste Management',
      teamId: 'crew-alpha-12',
      teamName: 'Doon Valley Sanitation Crew',
      authorizedServiceAreaIds: ['dehradun-central', 'rajpur-road', 'doon-valley'],
      supervisorName: 'Bhavya Pandey (Ward Supervisor)',
      supervisorPhone: 'bhavyapandey22995@gmail.com',
      isActive: true,
      isContractor: false,
    ),
    '+919876543210': const WorkerProfile(
      uid: 'mock-worker-sunita-002',
      tenantId: _defaultTenant,
      employeeCode: 'EVR-WTR-2044',
      displayName: 'Sunita Sharma',
      phoneNumber: '+919876543210',
      role: StaffRole.fieldWorker,
      departmentId: 'dept-water',
      departmentName: 'Water Supply & Sewerage',
      teamId: 'crew-beta-04',
      teamName: 'Jakhu Pipeline Maintenance',
      authorizedServiceAreaIds: ['ward-04', 'ward-05'],
      supervisorName: 'Anil Chauhan (Executive Engineer)',
      supervisorPhone: '+919816000002',
      isActive: true,
      isContractor: false,
    ),
    '+919111111111': const WorkerProfile(
      uid: 'mock-worker-inactive-003',
      tenantId: _defaultTenant,
      employeeCode: 'EVR-INACTIVE',
      displayName: 'Deactivated Worker',
      phoneNumber: '+919111111111',
      role: StaffRole.fieldWorker,
      departmentId: 'dept-swm',
      departmentName: 'Solid Waste Management',
      isActive: false,
    ),
  };

  // Pre-configured provisioned municipal supervisors/staff (email-based)
  static final Map<String, WorkerProfile> mockEmailDirectory = {
    'bhavyapandey22995@gmail.com': const WorkerProfile(
      uid: 'mock-supervisor-bhavya-001',
      tenantId: _defaultTenant,
      employeeCode: 'EVR-SUP-1001',
      displayName: 'Bhavya Pandey',
      phoneNumber: '+919412000001',
      email: 'bhavyapandey22995@gmail.com',
      role: StaffRole.supervisor,
      departmentId: '',
      departmentName: 'Municipal Inspectorate',
      teamId: 'zone-dehradun-hq',
      teamName: 'Dehradun Ward Inspectorate',
      authorizedServiceAreaIds: ['dehradun-central', 'rajpur-road', 'doon-valley', 'clock-tower'],
      isActive: true,
      isContractor: false,
    ),
    'inactive.sup@evora.gov.in': const WorkerProfile(
      uid: 'mock-supervisor-inactive',
      tenantId: _defaultTenant,
      employeeCode: 'EVR-SUP-000',
      displayName: 'Inactive Supervisor',
      phoneNumber: '+919000000000',
      email: 'inactive.sup@evora.gov.in',
      role: StaffRole.supervisor,
      departmentId: 'dept-swm',
      isActive: false,
    ),
  };

  @override
  Stream<WorkerProfile?> watchActiveWorker() => _profileController.stream;

  @override
  Future<void> requestOtp({required String phoneNumber}) async {
    if (simulateDelay) {
      await Future.delayed(const Duration(milliseconds: 300));
    }
  }

  @override
  Future<WorkerProfile> verifyOtp({
    required String phoneNumber,
    required String otpCode,
    String? verificationId,
  }) async {
    if (simulateDelay) {
      await Future.delayed(const Duration(milliseconds: 300));
    }
    final normalized = FirebaseAuthService.normalizePhoneNumber(phoneNumber);

    if (otpCode.trim() != '123456') {
      throw Exception('Invalid OTP code. For test number, use 123456.');
    }

    final worker = mockDirectory[normalized];
    if (worker == null || !worker.isActive) {
      throw UnregisteredWorkerException(normalized);
    }

    _currentProfile = worker;
    _profileController.add(worker);
    return worker;
  }

  @override
  Future<WorkerProfile> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (simulateDelay) {
      await Future.delayed(const Duration(milliseconds: 300));
    }
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      throw Exception('Please enter a valid municipal staff email address.');
    }
    if (password.trim().length < 6) {
      throw Exception('Invalid credentials.');
    }

    final staff = mockEmailDirectory[cleanEmail];
    if (staff == null || !staff.isActive) {
      throw UnregisteredWorkerException(
        cleanEmail,
        'Email $cleanEmail is not provisioned as an active municipal staff account.',
      );
    }

    _currentProfile = staff;
    _profileController.add(staff);
    return staff;
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    if (simulateDelay) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
    final cleanEmail = email.trim().toLowerCase();
    if (!mockEmailDirectory.containsKey(cleanEmail)) {
      throw UnregisteredWorkerException(cleanEmail);
    }
  }

  @override
  Future<bool> validateActiveSession() async {
    return _currentProfile != null && _currentProfile!.isActive;
  }

  @override
  Future<void> signOutAndPurgeCache() async {
    _currentProfile = null;
    _profileController.add(null);
  }

  void dispose() {
    _profileController.close();
  }
}
