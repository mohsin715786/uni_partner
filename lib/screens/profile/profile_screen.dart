import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:provider/provider.dart';
import 'package:uni_partner/providers/app_data_provider.dart';
import 'package:uni_partner/providers/auth_provider.dart';
import 'package:uni_partner/screens/attendance/attendance_screen.dart';
import 'package:uni_partner/screens/courses/courses_screen.dart';
import 'package:uni_partner/screens/profile/edit_profile_screen.dart';
import 'package:uni_partner/screens/settings/semester_setup_screen.dart';
import 'package:uni_partner/screens/timetable/timetable_screen.dart';
import 'package:uni_partner/utils/theme.dart';
import 'package:uni_partner/widgets/neo_card.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  void _showResetConfirmDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Reset All Data?'),
        content: const Text(
          'This will permanently delete your subjects, timetable, attendance records, assignments, and exams. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              await context.read<AppDataProvider>().resetAllData();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('All local academic data has been reset.'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            child: const Text(
              'Reset Data',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Profile & Hub'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // USER INFO CARD
            NeoCard(
              backgroundColor: NeoTheme.yellow,
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: NeoTheme.stroke,
                    child: Text(
                      user?.fullName.isNotEmpty == true
                          ? user!.fullName[0].toUpperCase()
                          : 'S',
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.fullName ?? 'Student User',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user?.email ?? 'student@uni.edu',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color: NeoTheme.stroke, width: 1.5),
                              ),
                              child: Text(
                                user?.department ?? 'Department',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: NeoTheme.mint,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color: NeoTheme.stroke, width: 1.5),
                              ),
                              child: Text(
                                user?.semester ?? 'Semester',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined,
                        color: NeoTheme.stroke),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const EditProfileScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ACADEMIC MANAGEMENT NAVIGATION
            const Text(
              'ACADEMIC MANAGEMENT',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: Colors.black54,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 10),

            NeoCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  // 1. Term & Semester Timeline
                  ListTile(
                    leading: const Icon(
                      Icons.date_range_outlined,
                      color: NeoTheme.stroke,
                    ),
                    title: const Text(
                      'Term Timeline',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle:
                        const Text('Configure start/end dates & exam weeks'),
                    trailing:
                        const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SemesterSetupScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(
                      height: 1, thickness: 1.5, color: NeoTheme.stroke),

                  // 2. My Courses
                  ListTile(
                    leading: const Icon(
                      Icons.book_outlined,
                      color: NeoTheme.stroke,
                    ),
                    title: const Text(
                      'My Courses Catalog',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text('Add, edit or remove subjects'),
                    trailing:
                        const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const CoursesScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(
                      height: 1, thickness: 1.5, color: NeoTheme.stroke),

                  // 3. Timetable
                  ListTile(
                    leading: const Icon(
                      Icons.calendar_month_outlined,
                      color: NeoTheme.stroke,
                    ),
                    title: const Text(
                      'Timetable',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text('Manage weekly class schedule'),
                    trailing:
                        const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TimetableScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(
                      height: 1, thickness: 1.5, color: NeoTheme.stroke),

                  // 4. Attendance
                  ListTile(
                    leading: const Icon(
                      Icons.fact_check_outlined,
                      color: NeoTheme.stroke,
                    ),
                    title: const Text(
                      'Attendance',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text('Update your course attendance'),
                    trailing:
                        const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AttendanceScreen(),
                        ),
                      );
                    },
                  ),
                  const Divider(
                      height: 1, thickness: 1.5, color: NeoTheme.stroke),

                  // 5. Add Home Screen Widget Tile
                  ListTile(
                    leading: const Icon(
                      Icons.widgets_outlined,
                      color: NeoTheme.stroke,
                    ),
                    title: const Text(
                      'Add Home Screen Widget',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle:
                        const Text('Pin UniPartner scrollable widget to launcher'),
                    trailing: const Icon(Icons.add_to_home_screen, size: 20),
                    onTap: () async {
                      final isSupported =
                          await HomeWidget.isRequestPinWidgetSupported();
                      if (isSupported == true) {
                        await HomeWidget.requestPinWidget(
                          name: 'UniPartnerWidgetProvider',
                          androidName: 'UniPartnerWidgetProvider',
                        );
                      } else {
                        if (context.mounted) {
                          showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Home Screen Widget'),
                              content: const Text(
                                'To add the UniPartner widget:\n\n'
                                '1. Go to your phone\'s Home Screen.\n'
                                '2. Touch and hold an empty space.\n'
                                '3. Tap Widgets -> UniPartner.\n'
                                '4. Drag and resize the widget on your screen!',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Got it'),
                                ),
                              ],
                            ),
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),



            // ACCOUNT & DANGER ZONE
            NeoCard(
              backgroundColor: Colors.red.shade50,
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.restore,
                      color: Colors.red,
                    ),
                    title: const Text(
                      'Reset All Academic Data',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.red,
                      ),
                    ),
                    subtitle: const Text(
                      'Clear subjects, timetable & attendance',
                    ),
                    onTap: () => _showResetConfirmDialog(context),
                  ),
                  const Divider(
                      height: 1, thickness: 1.5, color: NeoTheme.stroke),
                  ListTile(
                    leading: const Icon(
                      Icons.logout,
                      color: NeoTheme.stroke,
                    ),
                    title: const Text(
                      'Log Out',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text('Lock current student session'),
                    onTap: () async {
                      final navigator = Navigator.of(context);
                      await auth.logout();
                      if (context.mounted) {
                        navigator.pop();
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
