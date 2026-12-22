import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uni_partner/models/assignment_model.dart';
import 'package:uni_partner/models/attendance_model.dart';
import 'package:uni_partner/models/course_model.dart';
import 'package:uni_partner/models/exam_model.dart';
import 'package:uni_partner/models/semester_model.dart';
import 'package:uni_partner/models/semester_settings_model.dart';
import 'package:uni_partner/models/timetable_model.dart';
import 'package:uni_partner/models/user_model.dart';
import 'package:uni_partner/services/home_widget_sync_service.dart';
import 'package:uni_partner/services/kfueit_timetable_service.dart';
import 'package:uni_partner/services/notification_service.dart';

class AppDataProvider extends ChangeNotifier {
  // Storage Keys
  static const String _timetableKey = 'timetable_entries';
  static const String _attendanceKey = 'attendance_courses';
  static const String _assignmentsKey = 'assignments';
  static const String _currentCoursesKey = 'current_semester_courses';
  static const String _previousSemestersKey = 'previous_semesters';
  static const String _examsKey = 'exams';
  static const String _coursesKey = 'courses';
  static const String _semesterSettingsKey = 'semester_settings';

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  // In-Memory Data Lists
  List<TimetableEntry> _timetableEntries = [];
  List<AttendanceCourse> _attendanceCourses = [];
  List<Assignment> _assignments = [];
  List<CourseGrade> _currentSemesterCourses = [];
  List<SemesterResult> _previousSemesters = [];
  List<Exam> _exams = [];
  List<Course> _courses = [];
  SemesterSettings? _semesterSettings;

  // KFUEIT Timetable Sync State
  List<String> _availableClasses = [];
  String _selectedClass = '';
  DateTime? _timetableLastSyncedAt;
  bool _isSyncingTimetable = false;
  String? _timetableSyncError;

  List<String> get availableClasses => _availableClasses;
  String get selectedClass => _selectedClass;
  DateTime? get timetableLastSyncedAt => _timetableLastSyncedAt;
  bool get isSyncingTimetable => _isSyncingTimetable;
  String? get timetableSyncError => _timetableSyncError;

  AppDataProvider() {
    loadData();
  }

  void _syncHomeWidget() {
    HomeWidgetSyncService.instance.syncFromProvider(this);
  }

  // ==========================================
  // COURSE PARSING & DEDUPLICATION HELPERS
  // ==========================================
  ({String code, String title}) _parseKfueitCourse(String raw) {
    final trimmed = raw.trim();
    final match = RegExp(r'^([A-Za-z]+-\d+)\s*-\s*(.+)$').firstMatch(trimmed);
    if (match != null) {
      return (
        code: match.group(1)!.toUpperCase(),
        title: match.group(2)!.trim()
      );
    } else if (trimmed.contains('-')) {
      final firstHyphen = trimmed.indexOf('-');
      final code = trimmed.substring(0, firstHyphen).trim().toUpperCase();
      final title = trimmed.substring(firstHyphen + 1).trim();
      return (
        code: code.isEmpty ? 'KFUEIT' : code,
        title: title.isEmpty ? trimmed : title
      );
    } else {
      return (code: 'KFUEIT', title: trimmed);
    }
  }

  String _normalizeCourseTitle(String title) {
    String clean = title.trim();
    final prefixMatch = RegExp(r'^[A-Za-z]+-\d+\s*-\s*').firstMatch(clean);
    if (prefixMatch != null) {
      clean = clean.substring(prefixMatch.end).trim();
    }
    clean = clean.toLowerCase();
    clean = clean.replaceAll('&', ' ');
    clean = clean.replaceAll(RegExp(r'\band\b'), ' ');
    clean = clean.replaceAll(RegExp(r'\bv\b'), '5');
    clean = clean.replaceAll(RegExp(r'\biv\b'), '4');
    clean = clean.replaceAll(RegExp(r'\biii\b'), '3');
    clean = clean.replaceAll(RegExp(r'\bii\b'), '2');
    clean = clean.replaceAll(RegExp(r'\bi\b'), '1');
    clean = clean.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
    clean = clean.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean;
  }

  void _deduplicateCourses() {
    if (_courses.isEmpty) return;
    final Map<String, List<Course>> groups = {};
    for (final course in _courses) {
      final norm = _normalizeCourseTitle(course.courseName);
      groups.putIfAbsent(norm, () => []).add(course);
    }

    final List<Course> deduplicated = [];
    final codeRegex = RegExp(r'^[A-Za-z]+-\d+$');

    groups.forEach((normTitle, group) {
      final base = group.first;
      String bestCode = base.courseCode;
      String bestTitle = _parseKfueitCourse(base.courseName).title;
      int bestCreditHours = base.creditHours;
      String bestInstructor = base.instructor;

      for (final g in group) {
        final parsed = _parseKfueitCourse(g.courseName);
        if (parsed.title.length > bestTitle.length) {
          bestTitle = parsed.title;
        }
        if (codeRegex.hasMatch(g.courseCode)) {
          bestCode = g.courseCode;
          bestCreditHours = g.creditHours;
          if (g.instructor.trim().isNotEmpty) {
            bestInstructor = g.instructor;
          }
        } else if (codeRegex.hasMatch(parsed.code)) {
          bestCode = parsed.code;
        }
      }

      deduplicated.add(
        Course(
          id: base.id,
          courseName: bestTitle,
          courseCode: bestCode,
          creditHours: bestCreditHours,
          instructor: bestInstructor,
        ),
      );
    });

    _courses = deduplicated;
  }

  Future<void> _syncCoursesToAttendance() async {
    bool changed = false;
    for (final course in _courses) {
      final expectedTotal =
          AttendanceCourse.defaultSemesterLectures(course.creditHours);
      final existingIndex = _attendanceCourses.indexWhere((a) =>
          a.id == course.id ||
          (a.courseId != null && a.courseId == course.id) ||
          _normalizeCourseTitle(a.courseName) ==
              _normalizeCourseTitle(course.courseName));

      if (existingIndex == -1) {
        _attendanceCourses.add(
          AttendanceCourse(
            id: course.id,
            courseId: course.id,
            courseName: course.courseName,
            attendedClasses: 0,
            totalClasses: 0,
            creditHours: course.creditHours,
            semesterTotalClasses: expectedTotal,
          ),
        );
        changed = true;
      } else {
        final existing = _attendanceCourses[existingIndex];
        final int held = existing.totalClasses.clamp(0, expectedTotal);
        final int attended = existing.attendedClasses.clamp(0, held);

        if (existing.courseName != course.courseName ||
            existing.courseId != course.id ||
            existing.creditHours != course.creditHours ||
            existing.semesterTotalClasses != expectedTotal ||
            existing.totalClasses != held ||
            existing.attendedClasses != attended) {
          _attendanceCourses[existingIndex] = AttendanceCourse(
            id: existing.id,
            courseId: course.id,
            courseName: course.courseName,
            attendedClasses: attended,
            totalClasses: held,
            creditHours: course.creditHours,
            semesterTotalClasses: expectedTotal,
          );
          changed = true;
        }
      }
    }

    for (int i = 0; i < _attendanceCourses.length; i++) {
      final att = _attendanceCourses[i];
      final expectedTotal =
          AttendanceCourse.defaultSemesterLectures(att.creditHours);
      final int held = att.totalClasses.clamp(0, expectedTotal);
      final int attended = att.attendedClasses.clamp(0, held);
      if (att.totalClasses != held ||
          att.attendedClasses != attended ||
          att.semesterTotalClasses != expectedTotal) {
        _attendanceCourses[i] = AttendanceCourse(
          id: att.id,
          courseId: att.courseId,
          courseName: att.courseName,
          attendedClasses: attended,
          totalClasses: held,
          creditHours: att.creditHours,
          semesterTotalClasses: expectedTotal,
        );
        changed = true;
      }
    }

    if (changed) {
      await _saveAttendance();
    }
  }

  // ==========================================
  // PERSISTENCE LOADING
  // ==========================================
  Future<void> loadData() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Load Semester Settings
      final settingsString = prefs.getString(_semesterSettingsKey);
      if (settingsString != null && settingsString.isNotEmpty) {
        _semesterSettings = SemesterSettings.fromJson(
          jsonDecode(settingsString) as Map<String, dynamic>,
        );
      } else {
        _semesterSettings = null;
      }

      // Load Courses & Deduplicate
      final coursesString = prefs.getString(_coursesKey);
      if (coursesString != null && coursesString.isNotEmpty) {
        final List<dynamic> jsonList = jsonDecode(coursesString);
        _courses = jsonList
            .map((item) => Course.fromJson(item as Map<String, dynamic>))
            .toList();
        final beforeCount = _courses.length;
        _deduplicateCourses();
        if (_courses.length != beforeCount ||
            coursesString !=
                jsonEncode(_courses.map((e) => e.toJson()).toList())) {
          await _saveCourses();
        }
      } else {
        _courses = [];
      }

      // Load Attendance & Sync from _courses
      final attendanceString = prefs.getString(_attendanceKey);
      if (attendanceString != null && attendanceString.isNotEmpty) {
        final List<dynamic> jsonList = jsonDecode(attendanceString);
        _attendanceCourses = jsonList
            .map((item) =>
                AttendanceCourse.fromJson(item as Map<String, dynamic>))
            .toList();
      } else {
        _attendanceCourses = [];
      }
      await _syncCoursesToAttendance();

      // Load Timetable
      final timetableString = prefs.getString(_timetableKey);
      if (timetableString != null && timetableString.isNotEmpty) {
        final List<dynamic> jsonList = jsonDecode(timetableString);
        _timetableEntries = jsonList
            .map((item) =>
                TimetableEntry.fromJson(item as Map<String, dynamic>))
            .toList();
      } else {
        _timetableEntries = [];
      }

      // Load Assignments
      final assignmentsString = prefs.getString(_assignmentsKey);
      if (assignmentsString != null && assignmentsString.isNotEmpty) {
        final List<dynamic> jsonList = jsonDecode(assignmentsString);
        _assignments = jsonList
            .map((item) => Assignment.fromJson(item as Map<String, dynamic>))
            .toList();
      } else {
        _assignments = [];
      }

      // Load Current Semester Courses
      final currentCoursesString = prefs.getString(_currentCoursesKey);
      if (currentCoursesString != null && currentCoursesString.isNotEmpty) {
        final List<dynamic> jsonList = jsonDecode(currentCoursesString);
        _currentSemesterCourses = jsonList
            .map((item) => CourseGrade.fromJson(item as Map<String, dynamic>))
            .toList();
      } else {
        _currentSemesterCourses = [];
      }

      // Load Previous Semesters
      final previousSemestersString = prefs.getString(_previousSemestersKey);
      if (previousSemestersString != null &&
          previousSemestersString.isNotEmpty) {
        final List<dynamic> jsonList = jsonDecode(previousSemestersString);
        _previousSemesters = jsonList
            .map((item) =>
                SemesterResult.fromJson(item as Map<String, dynamic>))
            .toList();
      } else {
        _previousSemesters = [];
      }

      // Load Exams
      final examsString = prefs.getString(_examsKey);
      if (examsString != null && examsString.isNotEmpty) {
        final List<dynamic> jsonList = jsonDecode(examsString);
        _exams = jsonList
            .map((item) => Exam.fromJson(item as Map<String, dynamic>))
            .toList();
      } else {
        _exams = [];
      }

      // Perform KFUEIT Timetable 6:00 AM daily cutoff auto-sync check
      await syncKfueitTimetable(forceRefresh: false);

      // Synchronize notifications for future loaded exams, pending assignments, and class schedules
      await NotificationService.instance.syncExamReminders(_exams);
      await NotificationService.instance.syncAssignmentReminders(_assignments);
      await NotificationService.instance.syncClassReminders(_timetableEntries);

      _syncHomeWidget();
    } catch (e) {
      debugPrint('Error loading data from SharedPreferences: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ==========================================
  // KFUEIT TIMETABLE AUTO-SYNC & REFRESH
  // ==========================================
  Future<void> syncKfueitTimetable({
    String? targetClass,
    bool forceRefresh = false,
  }) async {
    _isSyncingTimetable = true;
    _timetableSyncError = null;
    notifyListeners();

    try {
      final service = KfueitTimetableService.instance;

      String className = targetClass ?? _selectedClass;
      if (className.trim().isEmpty) {
        final savedClass = await service.getSavedSelectedClass();
        if (savedClass != null && savedClass.trim().isNotEmpty) {
          className = savedClass;
        }
      }

      final result = await service.getTimetableForClass(
        targetClass: className,
        forceRefresh: forceRefresh,
      );

      _availableClasses = result.availableClasses;
      _timetableLastSyncedAt = result.lastSyncedAt;

      // Update matched canonical section name
      if (className.isNotEmpty && result.availableClasses.isNotEmpty) {
        final norm = className.toUpperCase().replaceAll(RegExp(r'[\s\-_]'), '');
        final canonical = result.availableClasses.firstWhere(
          (c) => c.toUpperCase().replaceAll(RegExp(r'[\s\-_]'), '') == norm,
          orElse: () => '',
        );
        if (canonical.isNotEmpty) {
          className = canonical;
        }
      }

      _selectedClass = className;
      if (className.isNotEmpty) {
        await service.saveSelectedClass(className);
      }

      // Preserve manually added entries created via AddClassScreen
      final manualEntries = _timetableEntries
          .where((entry) => !entry.id.startsWith('kfueit_'))
          .toList();

      if (className.isEmpty) {
        _timetableEntries = manualEntries;
        _timetableSyncError =
            result.errorMessage ?? 'Please select your class/section.';
      } else if (result.entries.isEmpty) {
        _timetableEntries = manualEntries;
        _timetableSyncError =
            result.errorMessage ?? 'No timetable entries found for "$className".';
      } else {
        // Filter out legacy uncoded manual entries if result.entries contains a synced entry on the same day with matching normalized course title
        final cleanedManualEntries = manualEntries.where((manual) {
          final normManual = _normalizeCourseTitle(manual.courseName);
          final hasSyncedDuplicate = result.entries.any((synced) =>
              synced.day.trim().toLowerCase() == manual.day.trim().toLowerCase() &&
              _normalizeCourseTitle(synced.courseName) == normManual);
          return !hasSyncedDuplicate;
        }).toList();

        _timetableEntries = [...cleanedManualEntries, ...result.entries];

        // Deduplicate existing courses first
        _deduplicateCourses();

        // Check if className matches student's own home profile section before auto-registering courses
        bool shouldRegisterCourses = false;
        try {
          final prefs = await SharedPreferences.getInstance();
          final userJsonString = prefs.getString('current_user');
          if (userJsonString != null && userJsonString.isNotEmpty) {
            final user = UserModel.fromJson(
              jsonDecode(userJsonString) as Map<String, dynamic>,
            );
            if (user.department.trim().isNotEmpty &&
                user.semester.trim().isNotEmpty) {
              final homeSection = '${user.department}-${user.semester}';
              final normHome =
                  homeSection.toUpperCase().replaceAll(RegExp(r'[\s\-_]'), '');
              final normClass =
                  className.toUpperCase().replaceAll(RegExp(r'[\s\-_]'), '');
              if (normHome == normClass) {
                shouldRegisterCourses = true;
              }
            }
          }
        } catch (e) {
          debugPrint('Error checking home profile section for courses: $e');
        }

        if (shouldRegisterCourses) {
          final codeRegex = RegExp(r'^[A-Za-z]+-\d+$');

          for (final entry in result.entries) {
            final parsed = _parseKfueitCourse(entry.courseName);
            final normParsedTitle = _normalizeCourseTitle(parsed.title);
            final isLab = RegExp(r'\blab\b', caseSensitive: false)
                .hasMatch(parsed.title);
            final crHours = isLab ? 1 : 3;

            // Look for existing course matching normalized title
            final existingIndex = _courses.indexWhere(
              (c) => _normalizeCourseTitle(c.courseName) == normParsedTitle,
            );

            if (existingIndex != -1) {
              final existing = _courses[existingIndex];
              if (!codeRegex.hasMatch(existing.courseCode) &&
                  codeRegex.hasMatch(parsed.code)) {
                _courses[existingIndex] = Course(
                  id: existing.id,
                  courseName: parsed.title,
                  courseCode: parsed.code,
                  creditHours: crHours,
                  instructor: existing.instructor,
                );
              }
            } else {
              final newCourse = Course(
                id: DateTime.now().millisecondsSinceEpoch.toString() +
                    parsed.title.hashCode.abs().toString(),
                courseName: parsed.title,
                courseCode: parsed.code,
                creditHours: crHours,
              );
              _courses.add(newCourse);
            }
          }
          await _saveCourses();
          await _syncCoursesToAttendance();
        }
      }

      await _saveTimetable();
      await NotificationService.instance
          .syncClassReminders(_timetableEntries);
      _syncHomeWidget();
    } catch (e) {
      debugPrint('Error syncing KFUEIT timetable: $e');
      _timetableSyncError = 'Sync error: $e';
    } finally {
      _isSyncingTimetable = false;
      notifyListeners();
    }
  }

  void setSelectedClass(String className) {
    if (_selectedClass != className) {
      _selectedClass = className;
      syncKfueitTimetable(targetClass: className, forceRefresh: false);
    }
  }

  // ==========================================
  // PERSISTENCE SAVING HELPERS
  // ==========================================
  Future<void> _saveSemesterSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_semesterSettings != null) {
        final jsonString = jsonEncode(_semesterSettings!.toJson());
        await prefs.setString(_semesterSettingsKey, jsonString);
      }
    } catch (e) {
      debugPrint('Error saving semester settings: $e');
    }
  }

  Future<void> _saveCourses() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = jsonEncode(_courses.map((e) => e.toJson()).toList());
      await prefs.setString(_coursesKey, jsonString);
    } catch (e) {
      debugPrint('Error saving courses: $e');
    }
  }

  Future<void> _saveTimetable() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString =
          jsonEncode(_timetableEntries.map((e) => e.toJson()).toList());
      await prefs.setString(_timetableKey, jsonString);
    } catch (e) {
      debugPrint('Error saving timetable: $e');
    }
  }

  Future<void> _saveAttendance() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString =
          jsonEncode(_attendanceCourses.map((e) => e.toJson()).toList());
      await prefs.setString(_attendanceKey, jsonString);
    } catch (e) {
      debugPrint('Error saving attendance: $e');
    }
  }

  Future<void> _saveAssignments() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString =
          jsonEncode(_assignments.map((e) => e.toJson()).toList());
      await prefs.setString(_assignmentsKey, jsonString);
    } catch (e) {
      debugPrint('Error saving assignments: $e');
    }
  }

  Future<void> _saveCurrentSemesterCourses() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = jsonEncode(
          _currentSemesterCourses.map((e) => e.toJson()).toList());
      await prefs.setString(_currentCoursesKey, jsonString);
    } catch (e) {
      debugPrint('Error saving current semester courses: $e');
    }
  }

  Future<void> savePreviousSemesters() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString =
          jsonEncode(_previousSemesters.map((e) => e.toJson()).toList());
      await prefs.setString(_previousSemestersKey, jsonString);
    } catch (e) {
      debugPrint('Error saving previous semesters: $e');
    }
  }

  Future<void> _saveExams() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString =
          jsonEncode(_exams.map((e) => e.toJson()).toList());
      await prefs.setString(_examsKey, jsonString);
    } catch (e) {
      debugPrint('Error saving exams: $e');
    }
  }

  Future<void> resetAllData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_timetableKey);
      await prefs.remove(_attendanceKey);
      await prefs.remove(_assignmentsKey);
      await prefs.remove(_currentCoursesKey);
      await prefs.remove(_previousSemestersKey);
      await prefs.remove(_examsKey);
      await prefs.remove(_coursesKey);
      await prefs.remove(_semesterSettingsKey);

      await KfueitTimetableService.instance.clearAllKfueitStorage();

      _timetableEntries = [];
      _attendanceCourses = [];
      _assignments = [];
      _currentSemesterCourses = [];
      _previousSemesters = [];
      _exams = [];
      _courses = [];
      _semesterSettings = null;

      _selectedClass = '';
      _availableClasses = [];
      _timetableLastSyncedAt = null;
      _timetableSyncError = null;

      await savePreviousSemesters();
      _syncHomeWidget();

      notifyListeners();
    } catch (e) {
      debugPrint('Error resetting data: $e');
    }
  }

  // ==========================================
  // SEMESTER SETTINGS
  // ==========================================
  SemesterSettings? get semesterSettings => _semesterSettings;

  void setSemesterSettings(SemesterSettings settings) {
    _semesterSettings = settings;
    notifyListeners();
    _saveSemesterSettings();
  }

  // ==========================================
  // COURSES
  // ==========================================
  List<Course> get courses => _courses;

  Course? getCourseById(String courseId) {
    try {
      return _courses.firstWhere((c) => c.id == courseId);
    } catch (_) {
      return null;
    }
  }

  void addCourse(Course course) {
    _courses.add(course);
    _syncCoursesToAttendance();
    notifyListeners();
    _saveCourses();
    _syncHomeWidget();
  }

  void updateCourse(Course updatedCourse) {
    final index = _courses.indexWhere((c) => c.id == updatedCourse.id);
    if (index != -1) {
      _courses[index] = updatedCourse;
      _syncCoursesToAttendance();
      notifyListeners();
      _saveCourses();
      _syncHomeWidget();
    }
  }

  void deleteCourse(String id) {
    _courses.removeWhere((c) => c.id == id);
    notifyListeners();
    _saveCourses();
    _syncHomeWidget();
  }

  // ==========================================
  // TIMETABLE
  // ==========================================
  List<TimetableEntry> get timetableEntries => _timetableEntries;

  /// Returns the number of weekly class slots for a given course ID.
  int getWeeklyClassCountForCourse(String courseId) {
    final targetCourse = getCourseById(courseId);
    return _timetableEntries.where((entry) {
      if (entry.courseId != null && entry.courseId == courseId) {
        return true;
      }
      if (targetCourse != null) {
        final normEntry = _normalizeCourseTitle(entry.courseName);
        final normTarget = _normalizeCourseTitle(targetCourse.courseName);
        if (normEntry == normTarget) {
          return true;
        }
      }
      return false;
    }).length;
  }

  void addTimetableEntry(TimetableEntry entry) {
    _timetableEntries.add(entry);
    notifyListeners();
    _saveTimetable();
    _syncHomeWidget();
  }

  void deleteTimetableEntry(String id) {
    _timetableEntries.removeWhere((entry) => entry.id == id);
    notifyListeners();
    _saveTimetable();
    _syncHomeWidget();
  }

  // ==========================================
  // ATTENDANCE
  // ==========================================
  List<AttendanceCourse> get attendanceCourses => _attendanceCourses;

  void addAttendanceCourse(AttendanceCourse course) {
    _attendanceCourses.add(course);
    notifyListeners();
    _saveAttendance();
    _syncHomeWidget();
  }

  void markPresent(String courseId) {
    final index = _attendanceCourses.indexWhere((c) => c.id == courseId);
    if (index != -1) {
      final course = _attendanceCourses[index];
      if (course.totalClasses >= course.semesterTotalClasses) return;
      course.markPresent();
      notifyListeners();
      _saveAttendance();
      _syncHomeWidget();
    }
  }

  void markAbsent(String courseId) {
    final index = _attendanceCourses.indexWhere((c) => c.id == courseId);
    if (index != -1) {
      final course = _attendanceCourses[index];
      if (course.totalClasses >= course.semesterTotalClasses) return;
      course.markAbsent();
      notifyListeners();
      _saveAttendance();
      _syncHomeWidget();
    }
  }

  void resetAttendance(String courseId) {
    final index = _attendanceCourses.indexWhere((c) => c.id == courseId);
    if (index != -1) {
      _attendanceCourses[index].resetAttendance();
      notifyListeners();
      _saveAttendance();
      _syncHomeWidget();
    }
  }

  void deleteAttendanceCourse(String courseId) {
    _attendanceCourses.removeWhere((c) => c.id == courseId);
    notifyListeners();
    _saveAttendance();
    _syncHomeWidget();
  }

  // ==========================================
  // ASSIGNMENTS
  // ==========================================
  List<Assignment> get assignments => _assignments;

  void addAssignment(Assignment assignment) {
    _assignments.add(assignment);
    notifyListeners();
    _saveAssignments();
    NotificationService.instance.syncAssignmentReminders(_assignments);
    _syncHomeWidget();
  }

  void toggleAssignmentCompleted(String id, bool value) {
    final index = _assignments.indexWhere((a) => a.id == id);
    if (index != -1) {
      _assignments[index].isCompleted = value;
      notifyListeners();
      _saveAssignments();
      NotificationService.instance.syncAssignmentReminders(_assignments);
      _syncHomeWidget();
    }
  }

  void deleteAssignment(String id) {
    final index = _assignments.indexWhere((a) => a.id == id);
    if (index != -1) {
      final notifId = NotificationService.instance.getAssignmentNotificationId(id);
      NotificationService.instance.cancelNotification(notifId);
      _assignments.removeAt(index);
      notifyListeners();
      _saveAssignments();
      NotificationService.instance.syncAssignmentReminders(_assignments);
      _syncHomeWidget();
    }
  }

  // ==========================================
  // GPA / CGPA
  // ==========================================
  List<CourseGrade> get currentSemesterCourses => _currentSemesterCourses;

  void addCurrentSemesterCourse(CourseGrade course) {
    _currentSemesterCourses.add(course);
    notifyListeners();
    _saveCurrentSemesterCourses();
  }

  void deleteCurrentSemesterCourse(String id) {
    _currentSemesterCourses.removeWhere((c) => c.id == id);
    notifyListeners();
    _saveCurrentSemesterCourses();
  }

  List<SemesterResult> get previousSemesters => _previousSemesters;

  // ==========================================
  // EXAMS
  // ==========================================
  List<Exam> get exams => _exams;

  Exam? get nextUpcomingExam {
    final futureExams = _exams.where((e) => !e.isPast).toList();
    if (futureExams.isEmpty) return null;
    futureExams.sort((a, b) => a.examDateTime.compareTo(b.examDateTime));
    return futureExams.first;
  }

  void addExam(Exam exam) {
    _exams.add(exam);
    notifyListeners();
    _saveExams();
    _syncHomeWidget();
  }

  void deleteExam(String id) {
    _exams.removeWhere((e) => e.id == id);
    notifyListeners();
    _saveExams();
    _syncHomeWidget();
  }
}
