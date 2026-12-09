import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/od_models.dart';
import '../theme/app_theme.dart';

class ApprovalTimeline extends StatelessWidget {
  final OdRequest request;

  const ApprovalTimeline({
    super.key,
    required this.request,
  });

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd MMM yyyy, hh:mm a');

    // Step 1: Student Submission (always done)
    final step1Title = 'Application Submitted';
    final step1Sub = 'Submitted by ${request.studentName} (${request.rollNumber})';
    final step1Date = dateFormat.format(request.appliedAt);

    // Step 2: Mentor Endorsement
    bool step2Done = false;
    bool step2Rejected = request.status == OdStatus.rejectedMentor;
    String step2Title = 'Mentor Review';
    String step2Sub = 'Assigned to ${request.mentorName}';
    String? step2Date;
    String? step2Remarks = request.mentorRemarks;

    if (request.mentorReviewedAt != null) {
      step2Done = true;
      step2Date = dateFormat.format(request.mentorReviewedAt!);
      if (step2Rejected) {
        step2Title = 'Declined by Mentor';
      } else {
        step2Title = 'Endorsed by Mentor';
      }
    } else {
      step2Title = 'Awaiting Mentor Review';
    }

    // Step 3: HOD Approval
    bool step3Done = false;
    bool step3Rejected = request.status == OdStatus.rejectedHod;
    String step3Title = 'HOD Authorization';
    String step3Sub = 'Dept. of Computer Science & Engineering';
    String? step3Date;
    String? step3Remarks = request.hodRemarks;

    if (request.hodReviewedAt != null) {
      step3Done = true;
      step3Date = dateFormat.format(request.hodReviewedAt!);
      if (step3Rejected) {
        step3Title = 'Declined by HOD';
      } else {
        step3Title = 'Sanctioned by HOD';
      }
    } else if (step2Done && !step2Rejected) {
      step3Title = 'Awaiting HOD Final Approval';
    } else {
      step3Title = 'HOD Approval (Queued)';
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.route_rounded, size: 20, color: AppColors.primaryLight),
              const SizedBox(width: 8),
              Text(
                'Approval Trail & Verification',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _buildTimelineNode(
            context: context,
            icon: Icons.check_circle_rounded,
            iconColor: AppColors.success,
            title: step1Title,
            subtitle: step1Sub,
            date: step1Date,
            isLast: false,
            isCompleted: true,
          ),
          _buildTimelineNode(
            context: context,
            icon: step2Rejected
                ? Icons.cancel_rounded
                : (step2Done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded),
            iconColor: step2Rejected
                ? AppColors.error
                : (step2Done ? AppColors.success : AppColors.warning),
            title: step2Title,
            subtitle: step2Sub,
            date: step2Date,
            remarks: step2Remarks,
            isLast: false,
            isCompleted: step2Done,
            isRejected: step2Rejected,
          ),
          _buildTimelineNode(
            context: context,
            icon: step3Rejected
                ? Icons.cancel_rounded
                : (step3Done ? Icons.verified_rounded : Icons.radio_button_unchecked_rounded),
            iconColor: step3Rejected
                ? AppColors.error
                : (step3Done ? AppColors.success : AppColors.textMuted),
            title: step3Title,
            subtitle: step3Sub,
            date: step3Date,
            remarks: step3Remarks,
            isLast: true,
            isCompleted: step3Done,
            isRejected: step3Rejected,
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineNode({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    String? date,
    String? remarks,
    required bool isLast,
    required bool isCompleted,
    bool isRejected = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
                border: Border.all(color: iconColor, width: 1.5),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 48,
                color: isCompleted ? AppColors.success.withValues(alpha: 0.5) : AppColors.cardBorder,
              ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: isLast ? 0 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (date != null)
                      Text(
                        date,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (remarks != null && remarks.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isRejected
                          ? AppColors.errorBg
                          : AppColors.scaffoldBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isRejected
                            ? AppColors.error.withValues(alpha: 0.3)
                            : AppColors.cardBorder,
                      ),
                    ),
                    child: Text(
                      '"$remarks"',
                      style: TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: isRejected ? AppColors.error : AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

