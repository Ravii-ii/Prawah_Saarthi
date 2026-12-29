import 'package:flutter/material.dart';

class LeaveRequestStatusChip extends StatelessWidget {
  const LeaveRequestStatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final colors = leaveStatusColors(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        leaveStatusLabel(status),
        style: TextStyle(
          color: colors.foreground,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

({Color background, Color foreground}) leaveStatusColors(String status) {
  return switch (status) {
    'approved' => (
      background: const Color(0xFFE7F5EC),
      foreground: const Color(0xFF177245),
    ),
    'rejected' => (
      background: const Color(0xFFFFECEA),
      foreground: const Color(0xFFB42318),
    ),
    _ => (
      background: const Color(0xFFFFF3D6),
      foreground: const Color(0xFF9A6700),
    ),
  };
}

String leaveStatusLabel(String status) => switch (status) {
  'approved' => 'Approved',
  'rejected' => 'Rejected',
  _ => 'Pending',
};

String formatLeaveDate(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatMediumDate(date);
