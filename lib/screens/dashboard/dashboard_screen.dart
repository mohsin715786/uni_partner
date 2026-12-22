import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uni_partner/models/assignment_model.dart';
import 'package:uni_partner/models/attendance_model.dart';
import 'package:uni_partner/models/timetable_model.dart';
import 'package:uni_partner/providers/app_data_provider.dart';
import 'package:uni_partner/providers/auth_provider.dart';
import 'package:uni_partner/screens/profile/profile_screen.dart';
import 'package:uni_partner/utils/theme.dart';
import 'package:uni_partner/widgets/dashboard_card.dart';
import 'package:uni_partner/widgets/neo_card.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  // ==========================================
  // NEXT CLASS CALCULATION HELPERS
  // ==========================================
  int _weekdayToInt(String day) {
    switch (day.trim().toLowerCase()) {
      case 'monday':
        return DateTime.monday;
      case 'tuesday':
        return DateTime.tuesday;
      case 'wednesday':
        return DateTime.wednesday;
      case 'thursday':
        return DateTime.thursday;
      case 'friday':
        return DateTime.friday;
      case 'saturday':
        return DateTime.saturday;
      case 'sunday':
        return DateTime.sunday;
      default:
        return DateTime.monday;
    }
  }

  TimeOfDay? _parseTimeString(String timeStr) {
    try {
      final cleanStr = timeStr.trim().toUpperCase();
      if (cleanStr.isEmpty) return null;

      final parts = cleanStr.split(RegExp(r'\s+'));

      if (parts.length == 2) {
        final timeParts = parts[0].split(':');
        if (timeParts.length != 2) return null;

        final rawHour = int.tryParse(timeParts[0]);
        final minute = int.tryParse(timeParts[1]);
        final period = parts[1];

        if (rawHour == null || minute == null) return null;
        if (rawHour < 1 || rawHour > 12) return null;
        if (minute < 0 || minute > 59) return null;
        if (period != 'AM' && period != 'PM') return null;

        int hour = rawHour;
        if (period == 'PM' && hour < 12) {
          hour += 12;
        } else if (period == 'AM' && hour == 12) {
          hour = 0;
        }

        return TimeOfDay(hour: hour, minute: minute);
      } else if (parts.length == 1) {
        final timeParts = parts[0].split(':');
        if (timeParts.length != 2) return null;

        final hour = int.tryParse(timeParts[0]);
        final minute = int.tryParse(timeParts[1]);

        if (hour == null || minute == null) return null;
        if (hour < 0 || hour > 23) return null;
        if (minute < 0 || minute > 59) return null;

        return TimeOfDay(hour: hour, minute: minute);
      }

      return null;
    } catch (_) {
      return null;
    }
  }

  DateTime? _getNextOccurrence(TimetableEntry entry, DateTime now) {
    final targetWeekday = _weekdayToInt(entry.day);
    final startTod = _parseTimeString(entry.startTime);
    if (startTod == null) return null;

    int daysAhead = targetWeekday - now.weekday;

    if (daysAhead < 0) {
      daysAhead += 7;
    } else if (daysAhead == 0) {
      final candidate = DateTime(
        now.year,
        now.month,
        now.day,
        startTod.hour,
        startTod.minute,
      );
      if (candidate.isBefore(now)) {
        daysAhead = 7;
      }
    }

    return DateTime(
      now.year,
      now.month,
      now.day + daysAhead,
      startTod.hour,
      startTod.minute,
    );
  }

  _NextClassInfo? _calculateNextUpcomingClass(
      List<TimetableEntry> entries, DateTime now) {
    if (entries.isEmpty) return null;

    _NextClassInfo? nextInfo;

    for (final entry in entries) {
      final occ = _getNextOccurrence(entry, now);
      if (occ == null) continue;

      if (nextInfo == null || occ.isBefore(nextInfo.classDateTime)) {
        nextInfo = _NextClassInfo(entry: entry, classDateTime: occ);
      }
    }

    return nextInfo;
  }

  String _getTimeUntilClass(DateTime classDateTime) {
    final now = DateTime.now();
    final diff = classDateTime.difference(now);

    if (diff.isNegative) return 'Starting now';

    if (diff.inHours < 1) {
      final mins = diff.inMinutes;
      return 'In $mins ${mins == 1 ? 'min' : 'mins'}';
    } else if (diff.inHours < 24) {
      final hours = diff.inHours;
      return 'In $hours ${hours == 1 ? 'hour' : 'hours'}';
    } else {
      final days = diff.inDays;
      if (days == 1) return 'Tomorrow';
      return 'In $days days';
    }
  }

  String _getExamCountdownSummary(DateTime examDateTime) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final examDay =
        DateTime(examDateTime.year, examDateTime.month, examDateTime.day);

    final differenceInDays = examDay.difference(today).inDays;

    if (differenceInDays == 0) {
      return 'Today!';
    } else if (differenceInDays == 1) {
      return 'Tomorrow';
    } else if (differenceInDays < 14) {
      return 'In $differenceInDays Days';
    } else {
      final weeks = (differenceInDays / 7).round();
      return 'In $weeks Weeks';
    }
  }

  String _getDueBadgeText(Assignment a) {
    if (a.isCompleted) return 'Completed';
    if (a.isOverdue) return 'Overdue';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(a.dueDate.year, a.dueDate.month, a.dueDate.day);
    final diff = dueDay.difference(today).inDays;
    if (diff == 0) return 'Due Today';
    if (diff == 1) return 'Due Tomorrow';
    return 'In $diff Days';
  }

  @override
  Widget build(BuildContext context) {
    final appData = context.watch<AppDataProvider>();
    final auth = context.watch<AuthProvider>();

    final user = auth.currentUser;
    final userName = user?.fullName.split(' ').first ?? 'Student';

    final now = DateTime.now();

    // 1. Next Upcoming Class
    final nextClassInfo =
        _calculateNextUpcomingClass(appData.timetableEntries, now);

    // 2. Pending Assignments
    final pendingAssignments =
        appData.assignments.where((a) => !a.isCompleted).toList();
    final sortedPending = [...pendingAssignments]
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    // 3. Next Upcoming Exam
    final nextExam = appData.nextUpcomingExam;

    // 4. Overall Attendance
    double overallAttendance = 0.0;
    if (appData.attendanceCourses.isNotEmpty) {
      double totalPercentage = 0.0;
      for (final course in appData.attendanceCourses) {
        totalPercentage += course.attendancePercentage;
      }
      overallAttendance = totalPercentage / appData.attendanceCourses.length;
    }

    // 5. Attendance Alerts
    final lowAttendanceCourses = appData.attendanceCourses
        .where((c) =>
            c.totalClasses > 0 &&
            c.attendancePercentage <
                AttendanceCourse.requiredAttendance)
        .toList();

    AttendanceCourse? lowestCourse;
    if (lowAttendanceCourses.isNotEmpty) {
      lowAttendanceCourses.sort(
        (a, b) => a.attendancePercentage.compareTo(b.attendancePercentage),
      );
      lowestCourse = lowAttendanceCourses.first;
    }

    // 6. Dynamic Daily Briefing Rule Engine Items
    final List<_BriefingItem> briefingItems = [];

    final overdueAssignments =
        appData.assignments.where((a) => a.isOverdue).toList();
    if (overdueAssignments.isNotEmpty) {
      briefingItems.add(
        _BriefingItem(
          icon: Icons.warning_amber_rounded,
          color: Colors.red,
          message:
              'You have ${overdueAssignments.length} overdue ${overdueAssignments.length == 1 ? 'assignment' : 'assignments'}!',
        ),
      );
    }

    if (nextExam != null) {
      final examDay = DateTime(
        nextExam.examDateTime.year,
        nextExam.examDateTime.month,
        nextExam.examDateTime.day,
      );
      final today = DateTime(now.year, now.month, now.day);
      final diff = examDay.difference(today).inDays;

      if (diff == 0) {
        briefingItems.add(
          _BriefingItem(
            icon: Icons.event_available,
            color: Colors.red,
            message:
                'Exam Today: ${nextExam.courseName} (${nextExam.examTitle}) in Room ${nextExam.room}!',
          ),
        );
      } else if (diff > 0 && diff <= 7) {
        briefingItems.add(
          _BriefingItem(
            icon: Icons.event_note,
            color: Colors.orange.shade800,
            message:
                'Upcoming Exam: ${nextExam.courseName} in $diff ${diff == 1 ? 'day' : 'days'}.',
          ),
        );
      }
    }

    final dueTodayAssignments = appData.assignments.where((a) {
      if (a.isCompleted || a.isOverdue) return false;
      final dueDay = DateTime(a.dueDate.year, a.dueDate.month, a.dueDate.day);
      final today = DateTime(now.year, now.month, now.day);
      return dueDay.isAtSameMomentAs(today);
    }).toList();

    if (dueTodayAssignments.isNotEmpty) {
      briefingItems.add(
        _BriefingItem(
          icon: Icons.assignment_late,
          color: Colors.orange.shade900,
          message:
              '${dueTodayAssignments.length} ${dueTodayAssignments.length == 1 ? 'assignment' : 'assignments'} due today.',
        ),
      );
    }

    if (lowestCourse != null) {
      briefingItems.add(
        _BriefingItem(
          icon: Icons.fact_check,
          color: Colors.amber.shade900,
          message:
              'Low attendance in ${lowestCourse.courseName} (${lowestCourse.attendancePercentage.toStringAsFixed(0)}%). Attend next ${lowestCourse.classesNeededToReachTarget} ${lowestCourse.classesNeededToReachTarget == 1 ? 'class' : 'classes'} to reach 75%.',
        ),
      );
    }

    if (nextClassInfo != null) {
      final classDay = DateTime(
        nextClassInfo.classDateTime.year,
        nextClassInfo.classDateTime.month,
        nextClassInfo.classDateTime.day,
      );
      final today = DateTime(now.year, now.month, now.day);

      if (classDay.isAtSameMomentAs(today)) {
        briefingItems.add(
          _BriefingItem(
            icon: Icons.schedule,
            color: Colors.indigo,
            message:
                'Next Class Today: ${nextClassInfo.entry.courseName} at ${nextClassInfo.entry.startTime} (${nextClassInfo.entry.room}).',
          ),
        );
      }
    }

    if (briefingItems.isEmpty) {
      briefingItems.add(
        const _BriefingItem(
          icon: Icons.check_circle_outline,
          color: Colors.green,
          message: "You're all caught up! No urgent academic tasks today.",
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.account_circle_outlined, size: 28),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const ProfileScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // GREETING HEADER
            Row(
              children: [
                Text(
                  'Good Morning, $userName',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(width: 8),
                const Text('👋', style: TextStyle(fontSize: 22)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              "Here's what needs your attention today.",
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 16),

            // DAILY BRIEFING CARD
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.lightbulb_outline,
                          color: Colors.amber,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          "Today's Briefing",
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          'Local Smart Sync',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey[500],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    ...briefingItems.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 10.0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              item.icon,
                              size: 20,
                              color: item.color,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                item.message,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.grey[850],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // NEXT CLASS CARD
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              color: Colors.indigo.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.indigo,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'NEXT CLASS',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            const Icon(
                              Icons.access_time_filled,
                              size: 16,
                              color: Colors.indigo,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              nextClassInfo == null
                                  ? 'No classes'
                                  : _getTimeUntilClass(
                                      nextClassInfo.classDateTime,
                                    ),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.indigo,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      nextClassInfo == null
                          ? 'No upcoming classes'
                          : nextClassInfo.entry.courseName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (nextClassInfo != null)
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule,
                            size: 18,
                            color: Colors.grey,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${nextClassInfo.entry.startTime} - ${nextClassInfo.entry.endTime}',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(width: 16),
                          const Icon(
                            Icons.location_on,
                            size: 18,
                            color: Colors.grey,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Room: ${nextClassInfo.entry.room}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Text(
                        'Your timetable is currently empty',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[600],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // ACADEMIC SUMMARY CARDS (Balanced 2-Row Layout)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: DashboardCard(
                      title: 'Attendance',
                      value: '${overallAttendance.toStringAsFixed(0)}%',
                      subtitle: appData.attendanceCourses.isEmpty
                          ? 'No data'
                          : '${appData.attendanceCourses.length} Courses',
                      icon: Icons.fact_check,
                      color: Colors.orange,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DashboardCard(
                      title: 'Assignments',
                      value: '${pendingAssignments.length} Pending',
                      subtitle: sortedPending.isNotEmpty
                          ? 'Next: ${sortedPending.first.title}'
                          : 'No pending',
                      icon: Icons.assignment,
                      color: Colors.blue,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            NeoCard(
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: NeoTheme.pink,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: NeoTheme.stroke, width: 1.5),
                    ),
                    child: const Icon(
                      Icons.event_note,
                      size: 22,
                      color: NeoTheme.stroke,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Upcoming Exam',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          nextExam == null
                              ? 'None scheduled'
                              : '${nextExam.courseName} - ${nextExam.examTitle}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: NeoTheme.stroke,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: nextExam == null ? NeoTheme.mint : NeoTheme.yellow,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: NeoTheme.stroke, width: 1.5),
                    ),
                    child: Text(
                      nextExam == null
                          ? 'No Exam'
                          : _getExamCountdownSummary(nextExam.examDateTime),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: NeoTheme.stroke,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // UPCOMING ASSIGNMENTS REMINDERS SECTION
            NeoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.assignment_outlined,
                              color: NeoTheme.stroke, size: 20),
                          SizedBox(width: 8),
                          Text(
                            'Upcoming Assignments',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: NeoTheme.yellow,
                          borderRadius: BorderRadius.circular(10),
                          border:
                              Border.all(color: NeoTheme.stroke, width: 1.5),
                        ),
                        child: Text(
                          '${sortedPending.length} Pending',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1, thickness: 1.5, color: NeoTheme.stroke),
                  const SizedBox(height: 12),
                  if (sortedPending.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12.0),
                      child: Center(
                        child: Text(
                          "No pending assignments — you're all caught up!",
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                    )
                  else
                    ...sortedPending.take(3).map((assignment) {
                      final badgeText = _getDueBadgeText(assignment);
                      final isOverdue = assignment.isOverdue;
                      final isToday = badgeText == 'Due Today';

                      Color badgeBg = NeoTheme.blue;
                      if (isOverdue) badgeBg = NeoTheme.pink;
                      if (isToday) badgeBg = NeoTheme.orange;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10.0),
                        child: Row(
                          children: [
                            Checkbox(
                              value: assignment.isCompleted,
                              activeColor: NeoTheme.mint,
                              checkColor: NeoTheme.stroke,
                              onChanged: (val) {
                                if (val != null) {
                                  appData.toggleAssignmentCompleted(
                                      assignment.id, val);
                                }
                              },
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    assignment.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    assignment.courseName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: badgeBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: NeoTheme.stroke, width: 1.5),
                              ),
                              child: Text(
                                badgeText,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: NeoTheme.stroke,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ATTENDANCE WARNING CARD / ON-TRACK BANNER
            if (lowestCourse != null)
              Card(
                elevation: 0,
                color: Colors.amber.shade50,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.amber.shade200),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.amber.shade900,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Attendance Alert',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.amber.shade900,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${lowestCourse.courseName} attendance is ${lowestCourse.attendancePercentage.toStringAsFixed(0)}%. You need to attend the next ${lowestCourse.classesNeededToReachTarget} ${lowestCourse.classesNeededToReachTarget == 1 ? 'class' : 'classes'} to reach 75%.',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.amber.shade900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BriefingItem {
  final IconData icon;
  final Color color;
  final String message;

  const _BriefingItem({
    required this.icon,
    required this.color,
    required this.message,
  });
}

class _NextClassInfo {
  final TimetableEntry entry;
  final DateTime classDateTime;

  _NextClassInfo({
    required this.entry,
    required this.classDateTime,
  });
}
