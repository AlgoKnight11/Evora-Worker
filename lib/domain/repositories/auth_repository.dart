import '../models/worker_profile.dart';

/// Repository contract for municipally provisioned staff authentication
/// (Phone OTP for field crews & Email/Password for supervisors/staff).
/// Zero self-registration: only provisioned municipal accounts are admitted.
abstract class AuthRepository {
  Stream<WorkerProfile?> watchActiveWorker();

  Future<void> requestOtp({required String phoneNumber});

  Future<WorkerProfile> verifyOtp({
    required String phoneNumber,
    required String otpCode,
    String? verificationId,
  });

  /// Signs in a provisioned staff member or supervisor via Firebase Email & Password.
  Future<WorkerProfile> signInWithEmail({
    required String email,
    required String password,
  });

  /// Sends a password reset/setup email for an existing Firebase Auth staff account.
  Future<void> sendPasswordResetEmail({required String email});

  /// Verifies server-side tenant membership and active status (immediate revocation check).
  Future<bool> validateActiveSession();

  /// Signs out and purges locally cached sensitive task data.
  Future<void> signOutAndPurgeCache();
}
