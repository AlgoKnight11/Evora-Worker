import 'dart:async';
import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/services/foreground_dispatch_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../domain/enums/worker_enums.dart';
import '../../../domain/models/worker_profile.dart';
import '../../../domain/repositories/auth_repository.dart';
import '../models/auth_state.dart';
import '../services/firebase_auth_service.dart';
import '../services/mock_auth_service.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  // If Firebase is not initialized (e.g. in unit/widget test environments),
  // fallback gracefully to MockAuthService.
  if (Firebase.apps.isEmpty) {
    final mockService = MockAuthService();
    ref.onDispose(mockService.dispose);
    return mockService;
  }

  final service = FirebaseAuthService();
  ref.onDispose(service.dispose);
  return service;
});

final authNotifierProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final authRepo = ref.watch(authRepositoryProvider);
  SharedPreferences? prefs;
  try {
    prefs = ref.watch(sharedPreferencesProvider);
  } catch (_) {}
  return AuthNotifier(authRepo, prefs);
});

/// Convenience provider for reading the authenticated WorkerProfile
final currentWorkerProfileProvider = Provider<WorkerProfile?>((ref) {
  return ref.watch(authNotifierProvider).profile;
});

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthRepository _authRepo;
  final SharedPreferences? _prefs;
  Timer? _countdownTimer;

  AuthNotifier(this._authRepo, [this._prefs]) : super(_initialState(_prefs)) {
    // If state is already authenticated from persistent storage, sync with repository
    if (state.isAuthenticated && state.profile != null) {
      if (_authRepo is FirebaseAuthService) {
        _authRepo.setRestoredProfile(state.profile!);
      }
      NotificationService.instance.subscribeWorkerTopics(
        tenantId: state.profile!.tenantId,
        departmentId: state.profile!.departmentId,
        workerUid: state.profile!.uid,
      );
      ForegroundDispatchService.startDuty(
        tenantId: state.profile!.tenantId,
        departmentId: state.profile!.departmentId,
      );
    }

    // Listen to worker stream if available
    _authRepo.watchActiveWorker().listen((profile) {
      if (profile != null) {
        state = state.copyWith(
          status: AuthStatus.authenticated,
          profile: profile,
        );
        _persistProfile(profile);
        NotificationService.instance.subscribeWorkerTopics(
          tenantId: profile.tenantId,
          departmentId: profile.departmentId,
          workerUid: profile.uid,
        );
        ForegroundDispatchService.startDuty(
          tenantId: profile.tenantId,
          departmentId: profile.departmentId,
        );
      }
    });
  }

  static AuthState _initialState(SharedPreferences? prefs) {
    if (prefs != null) {
      final savedJson = prefs.getString(AppConstants.prefWorkerProfileJson);
      if (savedJson != null && savedJson.isNotEmpty) {
        try {
          final map = jsonDecode(savedJson) as Map<String, dynamic>;
          var profile = WorkerProfile.fromJson(map);
          // Auto-migrate any legacy pilot tenant ID or dummy crew from local device cache
          bool profileUpdated = false;
          if (profile.tenantId != AppConstants.defaultTenantId) {
            profile = profile.copyWith(tenantId: AppConstants.defaultTenantId);
            profileUpdated = true;
          }
          if (profile.teamName != null && profile.teamName!.contains('Mall Road')) {
            profile = profile.copyWith(
              teamName: 'Doon Valley Sanitation Crew',
              authorizedServiceAreaIds: const ['dehradun-central', 'rajpur-road', 'doon-valley'],
              supervisorName: 'Bhavya Pandey (Ward Supervisor)',
              supervisorPhone: 'bhavyapandey22995@gmail.com',
            );
            profileUpdated = true;
          }
          // Enforce role separation on cached session migration
          if (profile.email?.toLowerCase() == 'bhavyapandey22995@gmail.com' &&
              profile.role != StaffRole.supervisor) {
            profile = profile.copyWith(
              role: StaffRole.supervisor,
              departmentId: '',
              departmentName: 'Municipal Inspectorate',
            );
            profileUpdated = true;
          } else if (profile.phoneNumber.contains('9999999999') &&
              profile.role != StaffRole.fieldWorker) {
            profile = profile.copyWith(
              role: StaffRole.fieldWorker,
              departmentId: 'dept-swm',
              departmentName: 'Solid Waste Management',
            );
            profileUpdated = true;
          }
          if (profileUpdated) {
            prefs.setString(
              AppConstants.prefWorkerProfileJson,
              jsonEncode(profile.toJson()),
            );
          }
          if (profile.isActive) {
            return AuthState(
              status: AuthStatus.authenticated,
              profile: profile,
              phoneNumber: profile.phoneNumber,
            );
          }
        } catch (e) {
          debugPrint('[AuthNotifier] Error restoring saved worker profile: $e');
        }
      }
    }
    return const AuthState();
  }

  void _persistProfile(WorkerProfile profile) {
    _prefs?.setString(
      AppConstants.prefWorkerProfileJson,
      jsonEncode(profile.toJson()),
    );
  }

  void _clearPersistedProfile() {
    _prefs?.remove(AppConstants.prefWorkerProfileJson);
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    state = state.copyWith(resendCountdown: 60);

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (state.resendCountdown <= 1) {
        timer.cancel();
        state = state.copyWith(resendCountdown: 0);
      } else {
        state = state.copyWith(resendCountdown: state.resendCountdown - 1);
      }
    });
  }

  /// Sends phone verification OTP
  Future<void> sendOtp(String rawPhone) async {
    final cleanDigits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (cleanDigits.length < 10) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'Please enter a valid 10-digit phone number.',
      );
      return;
    }

    state = state.copyWith(
      status: AuthStatus.sendingOtp,
      phoneNumber: rawPhone,
      clearError: true,
    );

    final authRepo = _authRepo;
    if (authRepo is FirebaseAuthService) {
      await authRepo.sendVerificationCode(
        phoneNumber: rawPhone,
        forceResendingToken: state.resendToken,
        onCodeSent: (verificationId, resendToken) {
          state = state.copyWith(
            status: AuthStatus.otpSent,
            verificationId: verificationId,
            resendToken: resendToken,
            phoneNumber: rawPhone,
          );
          _startCountdown();
        },
        onError: (errorMsg) {
          state = state.copyWith(
            status: AuthStatus.error,
            errorMessage: errorMsg,
          );
        },
      );
    } else {
      // Mock / fallback repository
      try {
        await _authRepo.requestOtp(phoneNumber: rawPhone);
        state = state.copyWith(
          status: AuthStatus.otpSent,
          verificationId: 'mock-verification-id',
          phoneNumber: rawPhone,
        );
        _startCountdown();
      } catch (e) {
        state = state.copyWith(
          status: AuthStatus.error,
          errorMessage: e.toString(),
        );
      }
    }
  }

  /// Verifies submitted OTP code
  Future<bool> verifyOtp(String otpCode) async {
    if (state.phoneNumber == null) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'Missing phone number session. Please request OTP again.',
      );
      return false;
    }

    state = state.copyWith(
      status: AuthStatus.verifying,
      clearError: true,
    );

    try {
      final profile = await _authRepo.verifyOtp(
        phoneNumber: state.phoneNumber!,
        otpCode: otpCode,
        verificationId: state.verificationId,
      );

      _countdownTimer?.cancel();
      _persistProfile(profile);
      state = state.copyWith(
        status: AuthStatus.authenticated,
        profile: profile,
        resendCountdown: 0,
      );
      return true;
    } on UnregisteredWorkerException catch (e) {
      _countdownTimer?.cancel();
      state = state.copyWith(
        status: AuthStatus.unregisteredWorker,
        errorMessage: e.message,
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      );
      return false;
    }
  }

  /// Signs in an already-provisioned municipal staff member or supervisor using Email & Password.
  /// Zero self-registration: unprovisioned emails are rejected with [AuthStatus.unregisteredWorker].
  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'Please enter a valid municipal email address.',
      );
      return false;
    }
    if (password.isEmpty) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'Please enter your password.',
      );
      return false;
    }

    state = state.copyWith(
      status: AuthStatus.verifying,
      email: cleanEmail,
      clearError: true,
    );

    try {
      final profile = await _authRepo.signInWithEmail(
        email: cleanEmail,
        password: password,
      );

      _countdownTimer?.cancel();
      _persistProfile(profile);
      state = state.copyWith(
        status: AuthStatus.authenticated,
        profile: profile,
        email: profile.email ?? cleanEmail,
        phoneNumber: profile.phoneNumber,
        resendCountdown: 0,
      );
      return true;
    } on UnregisteredWorkerException catch (e) {
      _countdownTimer?.cancel();
      state = state.copyWith(
        status: AuthStatus.unregisteredWorker,
        email: cleanEmail,
        errorMessage: e.message,
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.error,
        email: cleanEmail,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      );
      return false;
    }
  }

  /// Sends password reset/setup email for an existing provisioned Firebase Auth account.
  Future<bool> sendPasswordResetEmail(String rawEmail) async {
    final cleanEmail = rawEmail.trim().toLowerCase();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: 'Enter your municipal email address first.',
      );
      return false;
    }
    try {
      await _authRepo.sendPasswordResetEmail(email: cleanEmail);
      state = state.copyWith(clearError: true);
      return true;
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.error,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      );
      return false;
    }
  }

  /// Sets worker profile directly (used by tests and seed actions)
  void setAuthenticatedWorker(WorkerProfile profile) {
    _countdownTimer?.cancel();
    _persistProfile(profile);
    state = state.copyWith(
      status: AuthStatus.authenticated,
      profile: profile,
      phoneNumber: profile.phoneNumber,
    );
  }

  /// Sets state to OTP sent without starting continuous timer (used by tests)
  void setOtpSentState({
    required String phoneNumber,
    String verificationId = 'mock-v-id',
    int resendCountdown = 60,
  }) {
    _countdownTimer?.cancel();
    state = state.copyWith(
      status: AuthStatus.otpSent,
      phoneNumber: phoneNumber,
      verificationId: verificationId,
      resendCountdown: resendCountdown,
    );
  }

  /// Clears any transient error message
  void clearError() {
    state = state.copyWith(clearError: true);
  }

  /// Re-sets back to phone number entry step
  void resetToPhoneInput() {
    _countdownTimer?.cancel();
    _clearPersistedProfile();
    state = state.copyWith(
      status: AuthStatus.unauthenticated,
      clearVerification: true,
      clearError: true,
      resendCountdown: 0,
    );
  }

  /// Signs out and resets state
  Future<void> signOut() async {
    _countdownTimer?.cancel();
    _clearPersistedProfile();
    await _authRepo.signOutAndPurgeCache();
    try {
      await ForegroundDispatchService.stopDuty();
    } catch (_) {}
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }
}
