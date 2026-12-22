import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:uni_partner/models/attendance_model.dart';
import 'package:uni_partner/providers/app_data_provider.dart';

class HomeWidgetSyncService {
  HomeWidgetSyncService._();
  static final HomeWidgetSyncService instance = HomeWidgetSyncService._();

  static const String _providerName = 'UniPartnerWidgetProvider';

  static const List<String> _daysFull = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _weekdaysShort = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> _monthsShort = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _normalizeTitle(String title) {
    String clean = title.trim();
    final prefixMatch = RegExp(r'^[A-Za-z]+-\d+\s*-\s*').firstMatch(clean);
    if (prefixMatch != null) {
      clean = clean.substring(prefixMatch.end).trim();
    }
    return clean.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  int _timeToMinutes(String timeStr) {
    try {
      final clean = timeStr.trim().toUpperCase();
      final parts = clean.split(RegExp(r'\s+'));
      final timeParts = parts[0].split(':');
      int hour = int.parse(timeParts[0]);
      int minute = int.parse(timeParts[1]);
      if (parts.length > 1) {
        final period = parts[1];
        if (period == 'PM' && hour < 12) hour += 12;
        if (period == 'AM' && hour == 12) hour = 0;
      }
      return hour * 60 + minute;
    } catch (_) {
      return 0;
    }
  }

  /// Syncs AppDataProvider state to native Android Home Screen widget.
  Future<void> syncFromProvider(AppDataProvider appData) async {
    try {
      final now = DateTime.now();
      final todayWeekdayFull = _daysFull[now.weekday - 1];

      final dateLabel =
          '${_weekdaysShort[now.weekday - 1]}, ${_monthsShort[now.month - 1]} ${now.day}';

      // 1. Filter and sort today's timetable classes
      final todayClasses = appData.timetableEntries
          .where((e) => e.day.trim().toLowerCase() == todayWeekdayFull.toLowerCase())
          .toList();

      todayClasses.sort((a, b) =>
          _timeToMinutes(a.startTime).compareTo(_timeToMinutes(b.startTime)));

      final summaryText = todayClasses.isEmpty
          ? 'No Classes Today'
          : '${todayClasses.length} ${todayClasses.length == 1 ? 'Class' : 'Classes'} Today';

      // 2. Check low attendance alert for today's classes
      final List<String> lowAttendanceWarnings = [];
      for (final entry in todayClasses) {
        final normCourse = _normalizeTitle(entry.courseName);
        final attCourse = appData.attendanceCourses.firstWhere(
          (a) =>
              (entry.courseId != null && a.courseId == entry.courseId) ||
              _normalizeTitle(a.courseName) == normCourse,
          orElse: () => AttendanceCourse(
            id: '',
            courseName: entry.courseName,
            attendedClasses: 0,
            totalClasses: 0,
          ),
        );

        if (attCourse.totalClasses > 0 &&
            attCourse.attendancePercentage < AttendanceCourse.requiredAttendance) {
          lowAttendanceWarnings.add(
            '⚠️ Low attendance in today\'s class: ${entry.courseName} (${attCourse.attendancePercentage.toStringAsFixed(1)}%)',
          );
        }
      }

      final lowAttendanceAlertStr = lowAttendanceWarnings.join('\n');

      // 3. Build unified JSON feed for widget ListView
      final List<Map<String, dynamic>> widgetItems = [];

      for (final entry in todayClasses) {
        final normCourse = _normalizeTitle(entry.courseName);
        final attCourse = appData.attendanceCourses.firstWhere(
          (a) =>
              (entry.courseId != null && a.courseId == entry.courseId) ||
              _normalizeTitle(a.courseName) == normCourse,
          orElse: () => AttendanceCourse(
            id: '',
            courseName: entry.courseName,
            attendedClasses: 0,
            totalClasses: 0,
          ),
        );

        final double pct = attCourse.attendancePercentage;
        final bool isLow = attCourse.totalClasses > 0 &&
            pct < AttendanceCourse.requiredAttendance;

        final badge = attCourse.totalClasses == 0
            ? 'New'
            : '${pct.toStringAsFixed(1)}%${isLow ? ' ⚠️' : ''}';

        widgetItems.add({
          'type': 'class',
          'title': entry.courseName,
          'subtitle':
              '${entry.startTime} - ${entry.endTime} • Room ${entry.room}',
          'badge': badge,
          'isAlert': isLow,
        });
      }

      // Sort pending assignments by due date
      final pendingAssignments = appData.assignments
          .where((a) => !a.isCompleted)
          .toList()
        ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

      final todayDay = DateTime(now.year, now.month, now.day);

      for (final assignment in pendingAssignments) {
        final dueDay = DateTime(
          assignment.dueDate.year,
          assignment.dueDate.month,
          assignment.dueDate.day,
        );

        final diffInDays = dueDay.difference(todayDay).inDays;
        String badge = 'IN ${diffInDays}d';
        bool isAlert = false;

        if (assignment.isOverdue) {
          badge = 'OVERDUE';
          isAlert = true;
        } else if (diffInDays == 0) {
          badge = 'DUE TODAY';
          isAlert = true;
        } else if (diffInDays == 1) {
          badge = 'DUE TOMORROW';
          isAlert = true;
        } else if (diffInDays <= 2) {
          isAlert = true;
        }

        final dueFormatted =
            '${_monthsShort[assignment.dueDate.month - 1]} ${assignment.dueDate.day}';

        widgetItems.add({
          'type': 'assignment',
          'title': assignment.title,
          'subtitle': '${assignment.courseName} • Due $dueFormatted',
          'badge': badge,
          'isAlert': isAlert,
        });
      }

      final widgetItemsJsonStr = jsonEncode(widgetItems);

      // Save widget data
      await HomeWidget.saveWidgetData('today_date_label', dateLabel);
      await HomeWidget.saveWidgetData('today_class_count', todayClasses.length);
      await HomeWidget.saveWidgetData('today_summary_text', summaryText);
      await HomeWidget.saveWidgetData(
          'low_attendance_alert', lowAttendanceAlertStr);
      await HomeWidget.saveWidgetData('widget_items_json', widgetItemsJsonStr);

      // Trigger Android Home Screen widget update
      await HomeWidget.updateWidget(
        name: _providerName,
        androidName: _providerName,
      );

      debugPrint(
          'Successfully synced Home Widget data: $summaryText, ${widgetItems.length} feed items.');
    } catch (e) {
      debugPrint('Error syncing Home Widget data: $e');
    }
  }
}
