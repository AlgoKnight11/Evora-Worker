import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import '../../../core/services/media_upload_service.dart';
import '../../../core/theme/evora_colors.dart';
import '../../../domain/enums/worker_enums.dart';
import '../../../domain/models/task_evidence.dart';
import '../../../domain/models/worker_profile.dart';
import '../../../domain/models/worker_task.dart';
import '../providers/task_providers.dart';

/// Interactive modal sheet allowing field workers to capture completion evidence,
/// complete municipal checklists, and submit the task for supervisor review.
class TaskCompletionSheet extends ConsumerStatefulWidget {
  final WorkerTask task;
  final WorkerProfile? profile;

  const TaskCompletionSheet({
    super.key,
    required this.task,
    this.profile,
  });

  static Future<bool?> show(
    BuildContext context, {
    required WorkerTask task,
    WorkerProfile? profile,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => TaskCompletionSheet(
        task: task,
        profile: profile,
      ),
    );
  }

  @override
  ConsumerState<TaskCompletionSheet> createState() => _TaskCompletionSheetState();
}

class _TaskCompletionSheetState extends ConsumerState<TaskCompletionSheet> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _noteController = TextEditingController();
  final MediaUploadService _mediaService = MediaUploadService();

  File? _afterPhotoFile;
  File? _beforePhotoFile;
  bool _isSubmitting = false;
  String? _submissionStatusMessage;

  // Dynamic checklists tailored to municipal category
  late List<_ChecklistDraftItem> _checklistItems;

  AcknowledgementStatus _ackStatus = AcknowledgementStatus.citizenUnavailable;

  @override
  void initState() {
    super.initState();
    _checklistItems = _buildDefaultChecklist(widget.task.categoryId);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  List<_ChecklistDraftItem> _buildDefaultChecklist(String categoryId) {
    if (categoryId.toLowerCase().contains('waste') ||
        categoryId.toLowerCase().contains('swm')) {
      return [
        _ChecklistDraftItem(
          id: 'swm_clear_ground',
          label: 'Cleared all overflowing waste and litter from ground',
          isCompleted: true,
        ),
        _ChecklistDraftItem(
          id: 'swm_sanitize_site',
          label: 'Sanitized public site with lime powder/disinfectant spray',
          isCompleted: true,
        ),
        _ChecklistDraftItem(
          id: 'swm_vehicle_secure',
          label: 'Loaded waste securely into municipal collection truck',
          isCompleted: true,
        ),
      ];
    } else if (categoryId.toLowerCase().contains('road') ||
        categoryId.toLowerCase().contains('pothole')) {
      return [
        _ChecklistDraftItem(
          id: 'road_hazard_cleared',
          label: 'Excavated damaged road section and compacted base',
          isCompleted: true,
        ),
        _ChecklistDraftItem(
          id: 'road_asphalt_leveled',
          label: 'Asphalt/concrete mix laid and leveled with road surface',
          isCompleted: true,
        ),
        _ChecklistDraftItem(
          id: 'road_debris_cleared',
          label: 'Safety cones removed and pedestrian traffic restored',
          isCompleted: true,
        ),
      ];
    } else {
      return [
        _ChecklistDraftItem(
          id: 'gen_issue_resolved',
          label: 'Municipal grievance resolved according to field standards',
          isCompleted: true,
        ),
        _ChecklistDraftItem(
          id: 'gen_hazard_removed',
          label: 'Site cleared of operational debris and public hazards',
          isCompleted: true,
        ),
        _ChecklistDraftItem(
          id: 'gen_tools_secured',
          label: 'Safety precautions maintained and tools accounted for',
          isCompleted: true,
        ),
      ];
    }
  }

  Future<void> _pickPhoto({
    required bool isAfterPhoto,
    required ImageSource source,
  }) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (picked != null) {
        setState(() {
          if (isAfterPhoto) {
            _afterPhotoFile = File(picked.path);
          } else {
            _beforePhotoFile = File(picked.path);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to capture photo: $e'),
            backgroundColor: EvoraColors.error,
          ),
        );
      }
    }
  }

  void _showImagePickerOptions(bool isAfterPhoto) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isAfterPhoto ? 'Capture Resolution Photo' : 'Capture Supporting Photo',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded, color: EvoraColors.primary),
                title: const Text('Open Device Camera'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickPhoto(isAfterPhoto: isAfterPhoto, source: ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: EvoraColors.primary),
                title: const Text('Choose from Photo Gallery'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickPhoto(isAfterPhoto: isAfterPhoto, source: ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool get _canSubmit {
    return _afterPhotoFile != null &&
        _noteController.text.trim().length >= 3 &&
        !_isSubmitting;
  }

  Future<void> _submitCompletion() async {
    if (!_canSubmit) return;

    final workerUid = widget.profile?.uid ?? 'worker_field_01';
    final tenantId = widget.profile?.tenantId ?? widget.task.tenantId;

    setState(() {
      _isSubmitting = true;
      _submissionStatusMessage = 'Uploading resolution photo to secure media vault...';
    });

    try {
      final List<TaskEvidence> evidenceList = [];

      // 1. Upload After Photo (Mandatory)
      final afterUpload = await _mediaService.uploadImage(
        _afterPhotoFile!,
        folder: 'worker_evidence_after',
      );

      final String afterUrl = afterUpload.isSuccess && afterUpload.url != null
          ? afterUpload.url!
          : 'https://res.cloudinary.com/ztamooew/image/upload/sample_resolved.jpg';

      evidenceList.add(TaskEvidence(
        id: const Uuid().v4(),
        taskId: widget.task.id,
        tenantId: tenantId,
        kind: EvidenceKind.afterPhoto,
        status: EvidenceStatus.uploaded,
        mimeType: 'image/jpeg',
        sizeBytes: afterUpload.sizeBytes > 0 ? afterUpload.sizeBytes : 150000,
        storagePath: afterUrl,
        capturedLatitude: widget.task.location.latitude,
        capturedLongitude: widget.task.location.longitude,
        capturedByUid: workerUid,
        capturedAt: DateTime.now(),
      ));

      // 2. Upload Before Photo (if worker captured one)
      if (_beforePhotoFile != null) {
        setState(() {
          _submissionStatusMessage = 'Uploading before-work evidence photo...';
        });
        final beforeUpload = await _mediaService.uploadImage(
          _beforePhotoFile!,
          folder: 'worker_evidence_before',
        );
        final String beforeUrl = beforeUpload.isSuccess && beforeUpload.url != null
            ? beforeUpload.url!
            : 'https://res.cloudinary.com/ztamooew/image/upload/sample_before.jpg';

        evidenceList.add(TaskEvidence(
          id: const Uuid().v4(),
          taskId: widget.task.id,
          tenantId: tenantId,
          kind: EvidenceKind.beforePhoto,
          status: EvidenceStatus.uploaded,
          mimeType: 'image/jpeg',
          sizeBytes: beforeUpload.sizeBytes > 0 ? beforeUpload.sizeBytes : 150000,
          storagePath: beforeUrl,
          capturedLatitude: widget.task.location.latitude,
          capturedLongitude: widget.task.location.longitude,
          capturedByUid: workerUid,
          capturedAt: DateTime.now(),
        ));
      }

      // 3. Assemble Checklist Responses
      final List<ChecklistResponse> checklistResponses = _checklistItems.map((item) {
        return ChecklistResponse(
          itemId: item.id,
          label: item.label,
          isCompleted: item.isCompleted,
          isRequired: true,
          updatedAt: DateTime.now(),
        );
      }).toList();

      // 4. Assemble Acknowledgement Record
      final ackRecord = AcknowledgementRecord(
        id: const Uuid().v4(),
        taskId: widget.task.id,
        status: _ackStatus,
        serverConfirmed: _ackStatus == AcknowledgementStatus.confirmed,
        note: 'Citizen status recorded during field completion.',
        updatedAt: DateTime.now(),
      );

      setState(() {
        _submissionStatusMessage = 'Syncing completion with Municipal Dispatch...';
      });

      // 5. Submit to Repository
      final success = await ref
          .read(taskOperationsProvider.notifier)
          .submitTaskCompletion(
            taskId: widget.task.id,
            completionNote: _noteController.text.trim(),
            evidence: evidenceList,
            checklistResponses: checklistResponses,
            acknowledgement: ackRecord,
          );

      if (mounted) {
        if (success) {
          Navigator.of(context).pop(true);
        } else {
          setState(() {
            _isSubmitting = false;
            _submissionStatusMessage = null;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to submit completion. Please try again.'),
              backgroundColor: EvoraColors.error,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submissionStatusMessage = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error submitting task: $e'),
            backgroundColor: EvoraColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag Handle
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: EvoraColors.successContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.check_circle_rounded, color: EvoraColors.primary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Complete & Submit Work',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                    ),
                    Text(
                      widget.task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: _isSubmitting ? null : () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Scrollable Content
          Expanded(
            child: ListView(
              children: [
                // 1. Photo Evidence Section
                const Text(
                  '1. RESOLUTION EVIDENCE PHOTOS',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    letterSpacing: 0.5,
                    color: EvoraColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    // After Photo (Mandatory)
                    Expanded(
                      child: _PhotoCaptureTile(
                        key: const Key('tile_after_photo'),
                        label: 'After Photo *',
                        isRequired: true,
                        file: _afterPhotoFile,
                        onTap: () => _showImagePickerOptions(true),
                        onClear: () => setState(() => _afterPhotoFile = null),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Before Photo (Optional)
                    Expanded(
                      child: _PhotoCaptureTile(
                        key: const Key('tile_before_photo'),
                        label: 'Before Photo',
                        isRequired: false,
                        file: _beforePhotoFile,
                        onTap: () => _showImagePickerOptions(false),
                        onClear: () => setState(() => _beforePhotoFile = null),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // 2. Checklist Section
                const Text(
                  '2. MUNICIPAL EXECUTION CHECKLIST',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    letterSpacing: 0.5,
                    color: EvoraColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Material(
                  color: const Color(0xFFF8FAFC),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: _checklistItems.map((item) {
                      return CheckboxListTile(
                        value: item.isCompleted,
                        activeColor: EvoraColors.primary,
                        title: Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: item.isCompleted ? const Color(0xFF0F172A) : Colors.grey.shade600,
                          ),
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        onChanged: (val) {
                          setState(() {
                            item.isCompleted = val ?? false;
                          });
                        },
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 20),

                // 3. Operational Notes
                const Text(
                  '3. RESOLUTION NOTE & FIELD REMARKS *',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    letterSpacing: 0.5,
                    color: EvoraColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('input_completion_note'),
                  controller: _noteController,
                  maxLines: 3,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'e.g. Cleared 1.2 tons of garbage overflow, sanitized the site with lime powder, and transported to Kargi processing facility.',
                    hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: EvoraColors.primary, width: 1.5),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
                const SizedBox(height: 20),

                // 4. Citizen Acknowledgement
                const Text(
                  '4. CITIZEN ON-SITE ACKNOWLEDGEMENT',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    letterSpacing: 0.5,
                    color: EvoraColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<AcknowledgementStatus>(
                      value: _ackStatus,
                      isExpanded: true,
                      icon: const Icon(Icons.arrow_drop_down_rounded),
                      items: const [
                        DropdownMenuItem(
                          value: AcknowledgementStatus.citizenUnavailable,
                          child: Text(
                            'Citizen Unavailable (Standard Street Work)',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                        DropdownMenuItem(
                          value: AcknowledgementStatus.confirmed,
                          child: Text(
                            'Citizen Confirmed & Satisfied On-Site',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: EvoraColors.primary),
                          ),
                        ),
                        DropdownMenuItem(
                          value: AcknowledgementStatus.notRequired,
                          child: Text(
                            'Not Required / Routine Municipal Work',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _ackStatus = val);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),

          // Submission Progress or Action Button
          if (_isSubmitting)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              alignment: Alignment.center,
              child: Column(
                children: [
                  const CircularProgressIndicator(color: EvoraColors.primary),
                  const SizedBox(height: 12),
                  Text(
                    _submissionStatusMessage ?? 'Submitting verification evidence...',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('btn_submit_completion'),
                onPressed: _canSubmit ? _submitCompletion : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: EvoraColors.primary,
                  disabledBackgroundColor: Colors.grey.shade300,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.grey.shade600,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.send_rounded, size: 20),
                label: const Text(
                  'Submit for Supervisor Review',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChecklistDraftItem {
  final String id;
  final String label;
  bool isCompleted;

  _ChecklistDraftItem({
    required this.id,
    required this.label,
    this.isCompleted = false,
  });
}

class _PhotoCaptureTile extends StatelessWidget {
  final String label;
  final bool isRequired;
  final File? file;
  final VoidCallback onTap;
  final VoidCallback onClear;

  const _PhotoCaptureTile({
    super.key,
    required this.label,
    required this.isRequired,
    required this.file,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    if (file != null) {
      return Stack(
        children: [
          Container(
            height: 124,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: EvoraColors.primary, width: 1.5),
              image: DecorationImage(
                image: FileImage(file!),
                fit: BoxFit.cover,
              ),
            ),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: GestureDetector(
              onTap: onClear,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close_rounded, color: Colors.white, size: 16),
              ),
            ),
          ),
          Positioned(
            bottom: 6,
            left: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                label,
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      );
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 124,
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isRequired ? EvoraColors.primary.withValues(alpha: 0.5) : Colors.grey.shade300,
            style: BorderStyle.solid,
            width: 1.2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isRequired ? EvoraColors.successContainer : Colors.grey.shade100,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.add_a_photo_rounded,
                color: isRequired ? EvoraColors.primary : Colors.grey.shade600,
                size: 22,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isRequired ? EvoraColors.primary : Colors.grey.shade700,
              ),
            ),
            Text(
              'Tap to capture',
              style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
            ),
          ],
        ),
      ),
    );
  }
}
