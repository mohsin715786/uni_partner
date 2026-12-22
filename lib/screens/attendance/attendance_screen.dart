import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uni_partner/models/attendance_model.dart';
import 'package:uni_partner/providers/app_data_provider.dart';
import 'package:uni_partner/screens/attendance/add_attendance_course_screen.dart';
import 'package:uni_partner/utils/theme.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  void _showDeleteDialog(AttendanceCourse course) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Attendance Course?'),
          content: Text(
            'Are you sure you want to delete ${course.courseName} from attendance tracking?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                context
                    .read<AppDataProvider>()
                    .deleteAttendanceCourse(course.id);
                Navigator.pop(dialogContext);
              },
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildAttendanceSummary(AttendanceCourse course) {
    if (course.totalClasses == 0) {
      return Text(
        'No lectures held yet • You can miss up to ${course.maxAllowedAbsences} of ${course.semesterTotalClasses} lectures.',
        style: const TextStyle(
          fontSize: 13,
          color: Colors.black54,
          fontWeight: FontWeight.w500,
        ),
      );
    }

    if (course.totalClasses >= course.semesterTotalClasses) {
      final isPassing =
          course.attendancePercentage >= AttendanceCourse.requiredAttendance;
      return Text(
        isPassing
            ? 'All ${course.semesterTotalClasses} lectures recorded! Attendance requirement (75%) fulfilled (${course.attendancePercentage.toStringAsFixed(1)}%).'
            : 'All ${course.semesterTotalClasses} lectures recorded. Final attendance (${course.attendancePercentage.toStringAsFixed(1)}%) is below 75%.',
        style: TextStyle(
          fontSize: 13,
          color: isPassing ? Colors.green : Colors.red,
          fontWeight: FontWeight.bold,
        ),
      );
    }

    if (!course.isTargetAchievable) {
      return Text(
        'Cannot reach 75% (${course.requiredSemesterClasses}/${course.semesterTotalClasses} required) even if you attend all ${course.remainingClasses} remaining lectures.',
        style: const TextStyle(
          fontSize: 13,
          color: Colors.red,
          fontWeight: FontWeight.bold,
        ),
      );
    }

    if (course.attendancePercentage >= AttendanceCourse.requiredAttendance) {
      if (course.remainingAllowedAbsences == 0) {
        return const Text(
          'On track! No absences left for this semester.',
          style: TextStyle(
            fontSize: 13,
            color: Colors.green,
            fontWeight: FontWeight.w500,
          ),
        );
      }
      return Text(
        'On track! You can miss ${course.remainingAllowedAbsences} more lecture${course.remainingAllowedAbsences == 1 ? '' : 's'} this semester.',
        style: const TextStyle(
          fontSize: 13,
          color: Colors.green,
          fontWeight: FontWeight.w500,
        ),
      );
    } else {
      if (course.remainingAllowedAbsences == 0) {
        return Text(
          'Low attendance! No absences left. Attend the next ${course.classesNeededToReachTarget} lecture${course.classesNeededToReachTarget == 1 ? '' : 's'} to reach 75%.',
          style: const TextStyle(
            fontSize: 13,
            color: Colors.red,
            fontWeight: FontWeight.bold,
          ),
        );
      }
      return Text(
        'Low attendance! Attend the next ${course.classesNeededToReachTarget} lecture${course.classesNeededToReachTarget == 1 ? '' : 's'} to reach 75%.',
        style: const TextStyle(
          fontSize: 13,
          color: Colors.red,
          fontWeight: FontWeight.bold,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appData = context.watch<AppDataProvider>();
    final courses = appData.attendanceCourses;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Card(
              elevation: 1,
              color: Colors.indigo.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Padding(
                padding:
                    EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      color: Colors.indigo,
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Required Attendance: 75%',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Colors.indigo,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Divider(height: 2, thickness: 2, color: NeoTheme.stroke),
          Expanded(
            child: courses.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.fact_check_outlined,
                          size: 64,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'No courses added yet.',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: Colors.grey,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Tap + to add a course.',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 88.0),
                    itemCount: courses.length,
                    itemBuilder: (context, index) {
                      final course = courses[index];
                      final percentage = course.attendancePercentage;
                      final isLow =
                          percentage < AttendanceCourse.requiredAttendance;
                      final isMaxReached =
                          course.totalClasses >= course.semesterTotalClasses;

                      return Card(
                        elevation: 2,
                        margin: const EdgeInsets.only(bottom: 16.0),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      course.courseName,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    onSelected: (value) {
                                      if (value == 'reset') {
                                        context
                                            .read<AppDataProvider>()
                                            .resetAttendance(course.id);
                                      } else if (value == 'delete') {
                                        _showDeleteDialog(course);
                                      }
                                    },
                                    itemBuilder: (context) => [
                                      const PopupMenuItem(
                                        value: 'reset',
                                        child: Text('Reset Attendance'),
                                      ),
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Delete'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${course.creditHours} Cr. Hr${course.creditHours == 1 ? '' : 's'} • ${course.semesterTotalClasses} Lectures',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.indigo.shade700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Wrap(
                                      spacing: 12,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          'Attended: ${course.attendedClasses} / ${course.totalClasses} held',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        Text(
                                          'Absences left: ${course.remainingAllowedAbsences} / ${course.maxAllowedAbsences}',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: Colors.grey,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isLow
                                          ? Colors.red.shade50
                                          : Colors.green.shade50,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: isLow
                                            ? Colors.red.shade200
                                            : Colors.green.shade200,
                                      ),
                                    ),
                                    child: Text(
                                      '${percentage.toStringAsFixed(1)}%',
                                      style: TextStyle(
                                        color: isLow
                                            ? Colors.red.shade700
                                            : Colors.green.shade700,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              LinearProgressIndicator(
                                value: course.totalClasses == 0
                                    ? 0.0
                                    : course.attendedClasses /
                                        course.totalClasses,
                                backgroundColor: Colors.grey.shade200,
                                color: isLow ? Colors.red : Colors.green,
                                minHeight: 8,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              const SizedBox(height: 12),
                              _buildAttendanceSummary(course),
                              const SizedBox(height: 12),
                              const Divider(height: 1),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      if (isMaxReached) {
                                        ScaffoldMessenger.of(context)
                                            .clearSnackBars();
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'All ${course.semesterTotalClasses} lectures for this semester are already recorded.',
                                            ),
                                            duration:
                                                const Duration(seconds: 2),
                                          ),
                                        );
                                      } else {
                                        context
                                            .read<AppDataProvider>()
                                            .markPresent(course.id);
                                      }
                                    },
                                    icon: Icon(
                                      Icons.check,
                                      color: isMaxReached
                                          ? Colors.grey
                                          : Colors.green,
                                      size: 18,
                                    ),
                                    label: const Text('Present'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: isMaxReached
                                          ? Colors.grey
                                          : Colors.green,
                                      side: BorderSide(
                                        color: isMaxReached
                                            ? Colors.grey.shade300
                                            : Colors.green,
                                      ),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      if (isMaxReached) {
                                        ScaffoldMessenger.of(context)
                                            .clearSnackBars();
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'All ${course.semesterTotalClasses} lectures for this semester are already recorded.',
                                            ),
                                            duration:
                                                const Duration(seconds: 2),
                                          ),
                                        );
                                      } else {
                                        context
                                            .read<AppDataProvider>()
                                            .markAbsent(course.id);
                                      }
                                    },
                                    icon: Icon(
                                      Icons.close,
                                      color: isMaxReached
                                          ? Colors.grey
                                          : Colors.red,
                                      size: 18,
                                    ),
                                    label: const Text('Absent'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: isMaxReached
                                          ? Colors.grey
                                          : Colors.red,
                                      side: BorderSide(
                                        color: isMaxReached
                                            ? Colors.grey.shade300
                                            : Colors.red,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final newAttendance = await Navigator.push<AttendanceCourse>(
            context,
            MaterialPageRoute(
              builder: (context) => const AddAttendanceCourseScreen(),
            ),
          );

          if (newAttendance != null && context.mounted) {
            context
                .read<AppDataProvider>()
                .addAttendanceCourse(newAttendance);
          }
        },
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
    );
  }
}
