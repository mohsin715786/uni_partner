import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uni_partner/models/semester_model.dart';
import 'package:uni_partner/providers/app_data_provider.dart';
import 'package:uni_partner/screens/gpa/add_course_grade_screen.dart';
import 'package:uni_partner/utils/gpa_calculator.dart';
import 'package:uni_partner/utils/theme.dart';
import 'package:uni_partner/widgets/neo_card.dart';

class GpaScreen extends StatefulWidget {
  const GpaScreen({super.key});

  @override
  State<GpaScreen> createState() => _GpaScreenState();
}

class _GpaScreenState extends State<GpaScreen> {
  // Target GPA Calculator Controllers
  final TextEditingController _targetCgpaController = TextEditingController();
  final TextEditingController _plannedCreditHoursController =
      TextEditingController();

  String? _targetCalculationResult;
  bool _targetHasError = false;

  @override
  void dispose() {
    _targetCgpaController.dispose();
    _plannedCreditHoursController.dispose();
    super.dispose();
  }

  void _calculateTargetGpa(double currentCgpa, int totalCredits) {
    final targetStr = _targetCgpaController.text.trim();
    final plannedStr = _plannedCreditHoursController.text.trim();

    final targetCgpa = double.tryParse(targetStr);
    final plannedCredits = int.tryParse(plannedStr);

    if (targetCgpa == null || plannedCredits == null || plannedCredits <= 0) {
      setState(() {
        _targetCalculationResult = 'Please enter valid target CGPA & credit hours.';
        _targetHasError = true;
      });
      return;
    }

    if (targetCgpa > 4.0 || targetCgpa < 0.0) {
      setState(() {
        _targetCalculationResult = 'Target CGPA must be between 0.0 and 4.0.';
        _targetHasError = true;
      });
      return;
    }

    final requiredGpa = GpaCalculator.calculateRequiredGpa(
      currentCgpa: currentCgpa,
      completedCredits: totalCredits,
      targetCgpa: targetCgpa,
      plannedCredits: plannedCredits,
    );

    setState(() {
      if (requiredGpa > 4.0) {
        _targetCalculationResult =
            'Required GPA (${requiredGpa.toStringAsFixed(2)}) exceeds 4.00. Unachievable in $plannedCredits credit hours.';
        _targetHasError = true;
      } else if (requiredGpa < 0.0) {
        _targetCalculationResult =
            'Target already achieved! Minimum 0.00 GPA required.';
        _targetHasError = false;
      } else {
        _targetCalculationResult =
            'You need a ${requiredGpa.toStringAsFixed(2)} GPA over your next $plannedCredits credit hours to reach $targetCgpa CGPA.';
        _targetHasError = false;
      }
    });
  }

  void _showDeleteGradeDialog(CourseGrade grade) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Delete Course Grade?'),
        content: Text('Remove ${grade.courseName} from current semester?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              context
                  .read<AppDataProvider>()
                  .deleteCurrentSemesterCourse(grade.id);
              Navigator.pop(dialogCtx);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appData = context.watch<AppDataProvider>();

    final currentCourses = appData.currentSemesterCourses;
    final previousSemesters = appData.previousSemesters;

    final currentGpa = GpaCalculator.calculateGpa(currentCourses);
    final cgpa = GpaCalculator.calculateCgpa(previousSemesters);

    final totalCompletedCredits =
        GpaCalculator.getTotalCreditHours(currentCourses) +
            GpaCalculator.getTotalCreditHoursFromSemesters(previousSemesters);

    return Scaffold(
      appBar: AppBar(
        title: const Text('GPA / CGPA Calculator'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // SUMMARY HEADER CARD
            NeoCard(
              backgroundColor: NeoTheme.yellow,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Current Semester GPA',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          currentGpa.toStringAsFixed(2),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: NeoTheme.stroke,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    height: 40,
                    width: 2,
                    color: NeoTheme.stroke,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Cumulative CGPA',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          cgpa.toStringAsFixed(2),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: NeoTheme.stroke,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // CURRENT SEMESTER COURSES SECTION
            const Text(
              'CURRENT SEMESTER COURSES',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: Colors.black54,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 10),

            if (currentCourses.isEmpty)
              NeoCard(
                child: const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Text(
                      'No course grades added for this semester.\nTap + below to add your grades.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black54),
                    ),
                  ),
                ),
              )
            else
              ...currentCourses.map(
                (grade) => Padding(
                  padding: const EdgeInsets.only(bottom: 10.0),
                  child: NeoCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                grade.courseName,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${grade.creditHours} Credit ${grade.creditHours == 1 ? 'Hour' : 'Hours'}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: NeoTheme.mint,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: NeoTheme.stroke,
                              width: 1.5,
                            ),
                          ),
                          child: Text(
                            grade.grade,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: NeoTheme.stroke,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                            size: 20,
                          ),
                          onPressed: () => _showDeleteGradeDialog(grade),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),

            // TARGET GPA CALCULATOR
            const Text(
              'TARGET GPA PLANNER',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: Colors.black54,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 10),

            NeoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Calculate Required Future GPA',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _targetCgpaController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Target CGPA',
                            hintText: 'e.g. 3.50',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _plannedCreditHoursController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Next Credits',
                            hintText: 'e.g. 18',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: () =>
                        _calculateTargetGpa(cgpa, totalCompletedCredits),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: NeoTheme.blue,
                      foregroundColor: NeoTheme.stroke,
                      minimumSize: const Size(double.infinity, 44),
                    ),
                    child: const Text(
                      'Calculate Target GPA',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (_targetCalculationResult != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _targetHasError
                            ? Colors.red.shade50
                            : NeoTheme.mint.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _targetHasError
                              ? Colors.red.shade300
                              : NeoTheme.stroke,
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        _targetCalculationResult!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: _targetHasError
                              ? Colors.red.shade900
                              : NeoTheme.stroke,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 80),
          ],
        ),
      ),

      // FloatingActionButton
      floatingActionButton: FloatingActionButton(
        heroTag: 'gpa_fab',
        onPressed: () async {
          final newCourse = await Navigator.push<CourseGrade>(
            context,
            MaterialPageRoute(
              builder: (context) => const AddCourseGradeScreen(),
            ),
          );

          if (newCourse != null && context.mounted) {
            final appData = context.read<AppDataProvider>();
            appData.addCurrentSemesterCourse(newCourse);
          }
        },
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
    );
  }
}
