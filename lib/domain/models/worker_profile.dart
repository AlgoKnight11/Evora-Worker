import '../enums/worker_enums.dart';

/// Provisioned Field Worker or Supervisor identity & tenant membership record.
/// Mapped to `tenants/{tenantId}/members/{uid}`.
class WorkerProfile {
  final String uid;
  final String tenantId;
  final String employeeCode;
  final String displayName;
  final String phoneNumber;
  final String? email;
  final StaffRole role;
  final String departmentId;
  final String? departmentName;
  final String? teamId;
  final String? teamName;
  final List<String> authorizedServiceAreaIds;
  final String? supervisorName;
  final String? supervisorPhone;
  final bool isActive;
  final bool isContractor;
  final DateTime? lastSessionValidatedAt;

  const WorkerProfile({
    required this.uid,
    required this.tenantId,
    required this.employeeCode,
    required this.displayName,
    required this.phoneNumber,
    this.email,
    this.role = StaffRole.fieldWorker,
    required this.departmentId,
    this.departmentName,
    this.teamId,
    this.teamName,
    this.authorizedServiceAreaIds = const [],
    this.supervisorName,
    this.supervisorPhone,
    this.isActive = true,
    this.isContractor = false,
    this.lastSessionValidatedAt,
  });

  bool get isSupervisor => role == StaffRole.supervisor;
  bool get isFieldWorker => role == StaffRole.fieldWorker;

  WorkerProfile copyWith({
    String? uid,
    String? tenantId,
    String? employeeCode,
    String? displayName,
    String? phoneNumber,
    String? email,
    StaffRole? role,
    String? departmentId,
    String? departmentName,
    String? teamId,
    String? teamName,
    List<String>? authorizedServiceAreaIds,
    String? supervisorName,
    String? supervisorPhone,
    bool? isActive,
    bool? isContractor,
    DateTime? lastSessionValidatedAt,
  }) {
    return WorkerProfile(
      uid: uid ?? this.uid,
      tenantId: tenantId ?? this.tenantId,
      employeeCode: employeeCode ?? this.employeeCode,
      displayName: displayName ?? this.displayName,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      email: email ?? this.email,
      role: role ?? this.role,
      departmentId: departmentId ?? this.departmentId,
      departmentName: departmentName ?? this.departmentName,
      teamId: teamId ?? this.teamId,
      teamName: teamName ?? this.teamName,
      authorizedServiceAreaIds: authorizedServiceAreaIds ?? this.authorizedServiceAreaIds,
      supervisorName: supervisorName ?? this.supervisorName,
      supervisorPhone: supervisorPhone ?? this.supervisorPhone,
      isActive: isActive ?? this.isActive,
      isContractor: isContractor ?? this.isContractor,
      lastSessionValidatedAt: lastSessionValidatedAt ?? this.lastSessionValidatedAt,
    );
  }

  factory WorkerProfile.fromJson(Map<String, dynamic> json) {
    return WorkerProfile(
      uid: json['uid'] as String? ?? '',
      tenantId: json['tenantId'] as String? ?? '',
      employeeCode: json['employeeCode'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      phoneNumber: json['phoneNumber'] as String? ?? '',
      email: json['email'] as String?,
      role: StaffRole.fromValue(json['role'] as String?),
      departmentId: json['departmentId'] as String? ?? '',
      departmentName: json['departmentName'] as String?,
      teamId: json['teamId'] as String?,
      teamName: json['teamName'] as String?,
      authorizedServiceAreaIds: (json['authorizedServiceAreaIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      supervisorName: json['supervisorName'] as String?,
      supervisorPhone: json['supervisorPhone'] as String?,
      isActive: json['isActive'] as bool? ?? false,
      isContractor: json['isContractor'] as bool? ?? false,
      lastSessionValidatedAt: json['lastSessionValidatedAt'] != null
          ? DateTime.tryParse(json['lastSessionValidatedAt'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'tenantId': tenantId,
      'employeeCode': employeeCode,
      'displayName': displayName,
      'phoneNumber': phoneNumber,
      if (email != null) 'email': email,
      'role': role.value,
      'departmentId': departmentId,
      if (departmentName != null) 'departmentName': departmentName,
      if (teamId != null) 'teamId': teamId,
      if (teamName != null) 'teamName': teamName,
      'authorizedServiceAreaIds': authorizedServiceAreaIds,
      if (supervisorName != null) 'supervisorName': supervisorName,
      if (supervisorPhone != null) 'supervisorPhone': supervisorPhone,
      'isActive': isActive,
      'isContractor': isContractor,
      if (lastSessionValidatedAt != null)
        'lastSessionValidatedAt': lastSessionValidatedAt!.toUtc().toIso8601String(),
    };
  }
}
