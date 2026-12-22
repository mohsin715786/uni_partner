class AttendanceCourse {
  final String id;
  final String? courseId;
  final String courseName;
  int attendedClasses;
  int totalClasses;
  int creditHours;
  int semesterTotalClasses;

  static const double requiredAttendance = 75.0;

  AttendanceCourse({
    required this.id,
    this.courseId,
    required this.courseName,
    int attendedClasses = 0,
    int totalClasses = 0,
    this.creditHours = 3,
    int? semesterTotalClasses,
  })  : semesterTotalClasses =
            semesterTotalClasses ?? defaultSemesterLectures(creditHours),
        totalClasses = totalClasses.clamp(
          0,
          semesterTotalClasses ?? defaultSemesterLectures(creditHours),
        ),
        attendedClasses = attendedClasses.clamp(
          0,
          totalClasses.clamp(
            0,
            semesterTotalClasses ?? defaultSemesterLectures(creditHours),
          ),
        );

  /// Standard semester lecture quota based on credit hours (32 for >=3 cr hr; 16 for 1-2 cr hr).
  static int defaultSemesterLectures(int creditHours) =>
      creditHours >= 3 ? 32 : 16;

  /// Calculates current attendance percentage (0 to 100) based on classes held so far.
  double get attendancePercentage {
    if (totalClasses <= 0) return 0.0;
    return ((attendedClasses / totalClasses) * 100.0).clamp(0.0, 100.0);
  }

  /// Number of absences recorded in held classes so far.
  int get absentClasses =>
      (totalClasses - attendedClasses).clamp(0, semesterTotalClasses);

  /// Remaining unheld lectures in the semester.
  int get remainingClasses =>
      (semesterTotalClasses - totalClasses).clamp(0, semesterTotalClasses);

  /// Minimum total attended classes required across the entire semester to hit 75%.
  int get requiredSemesterClasses =>
      (semesterTotalClasses * (requiredAttendance / 100.0)).ceil();

  /// Maximum total absences allowed across the entire semester.
  int get maxAllowedAbsences =>
      (semesterTotalClasses - requiredSemesterClasses)
          .clamp(0, semesterTotalClasses);

  /// Remaining allowed absences for the rest of the semester (never negative).
  int get remainingAllowedAbsences =>
      (maxAllowedAbsences - absentClasses).clamp(0, maxAllowedAbsences);

  /// Marks the student as Present for a class (increments both attended and held classes).
  void markPresent() {
    if (totalClasses >= semesterTotalClasses) return;
    totalClasses = (totalClasses + 1).clamp(0, semesterTotalClasses);
    attendedClasses = (attendedClasses + 1).clamp(0, totalClasses);
  }

  /// Marks the student as Absent for a class (increments held classes only).
  void markAbsent() {
    if (totalClasses >= semesterTotalClasses) return;
    totalClasses = (totalClasses + 1).clamp(0, semesterTotalClasses);
    attendedClasses = attendedClasses.clamp(0, totalClasses);
  }

  /// Resets attendance counts back to zero.
  void resetAttendance() {
    attendedClasses = 0;
    totalClasses = 0;
  }

  /// Calculates how many consecutive future classes must be attended to reach requiredAttendance (75%).
  int get classesNeededToReachTarget {
    if (totalClasses == 0 || attendancePercentage >= requiredAttendance) return 0;

    const double target = requiredAttendance / 100.0;
    final double needed =
        ((target * totalClasses) - attendedClasses) / (1.0 - target);

    final int result = needed.ceil();
    return result < 0 ? 0 : (result > 999 ? 999 : result);
  }

  /// Whether 75% attendance is still mathematically achievable by attending all remaining unheld classes.
  bool get isTargetAchievable =>
      (attendedClasses + remainingClasses) >= requiredSemesterClasses;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'courseId': courseId,
      'courseName': courseName,
      'attendedClasses': attendedClasses,
      'totalClasses': totalClasses,
      'creditHours': creditHours,
      'semesterTotalClasses': semesterTotalClasses,
    };
  }

  factory AttendanceCourse.fromJson(Map<String, dynamic> json) {
    final creditHours = json['creditHours'] as int? ?? 3;
    final int semesterTotalClasses = json['semesterTotalClasses'] as int? ??
        defaultSemesterLectures(creditHours);

    var rawTotal = json['totalClasses'] as int? ?? 0;
    var rawAttended = json['attendedClasses'] as int? ?? 0;

    // Legacy data migration: If 'semesterTotalClasses' is not present in json and totalClasses > attendedClasses + 5
    if (!json.containsKey('semesterTotalClasses') &&
        rawTotal > rawAttended + 5) {
      rawTotal = rawAttended;
    }

    final int clampedTotal = rawTotal.clamp(0, semesterTotalClasses);
    final int clampedAttended = rawAttended.clamp(0, clampedTotal);

    return AttendanceCourse(
      id: json['id'] as String,
      courseId: json['courseId'] as String?,
      courseName: json['courseName'] as String,
      attendedClasses: clampedAttended,
      totalClasses: clampedTotal,
      creditHours: creditHours,
      semesterTotalClasses: semesterTotalClasses,
    );
  }
}
