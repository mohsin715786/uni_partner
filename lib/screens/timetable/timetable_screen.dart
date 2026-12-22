import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uni_partner/models/timetable_model.dart';
import 'package:uni_partner/providers/app_data_provider.dart';
import 'package:uni_partner/screens/timetable/add_class_screen.dart';
import 'package:uni_partner/services/notification_service.dart';
import 'package:uni_partner/utils/theme.dart';
import 'package:uni_partner/widgets/neo_card.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  String selectedDay = 'Monday';

  final List<String> days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  /// Converts 12-hour AM/PM time string to minutes since midnight for chronological sorting.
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

  String _formatSyncTime(DateTime? dt) {
    if (dt == null) return 'Not Synced Yet';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final syncDay = DateTime(dt.year, dt.month, dt.day);

    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final hStr = hour.toString().padLeft(2, '0');
    final mStr = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';

    if (syncDay == today) {
      return 'Synced • Today at $hStr:$mStr $period';
    } else {
      return 'Synced • ${dt.day}/${dt.month}/${dt.year} $hStr:$mStr $period';
    }
  }

  Future<void> _showClassPickerDialog(
      BuildContext context, AppDataProvider appData) async {
    if (appData.availableClasses.isEmpty) {
      await appData.syncKfueitTimetable(forceRefresh: true);
      if (!context.mounted) return;
    }

    final classes = appData.availableClasses;

    if (!context.mounted) return;

    showDialog(
      context: context,
      builder: (dialogCtx) {
        String searchQuery = '';
        String manualSection = '';
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final filtered = classes
                .where((c) =>
                    c.toLowerCase().contains(searchQuery.toLowerCase().trim()))
                .toList();

            return AlertDialog(
              title: const Text('Select KFUEIT Class/Section'),
              content: SizedBox(
                width: double.maxFinite,
                height: 420,
                child: Column(
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search section (e.g. BSCS-7A)',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (val) {
                        setDialogState(() {
                          searchQuery = val;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    if (classes.isEmpty) ...[
                      const Text(
                        'Class list empty. Type section name manually:',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        decoration: const InputDecoration(
                          hintText: 'Type exact section (e.g. BSCS-7A)',
                          prefixIcon: Icon(Icons.edit_outlined),
                        ),
                        onChanged: (val) {
                          manualSection = val;
                        },
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: () {
                          final sec = manualSection.trim();
                          if (sec.isNotEmpty) {
                            Navigator.pop(dialogCtx);
                            appData.setSelectedClass(sec);
                          }
                        },
                        child: const Text('Use Typed Section'),
                      ),
                    ] else
                      Expanded(
                        child: filtered.isEmpty
                            ? const Center(child: Text('No classes match.'))
                            : ListView.builder(
                                itemCount: filtered.length,
                                itemBuilder: (ctx, index) {
                                  final className = filtered[index];
                                  final isSelected =
                                      className == appData.selectedClass;

                                  return ListTile(
                                    title: Text(
                                      className,
                                      style: TextStyle(
                                        fontWeight: isSelected
                                            ? FontWeight.w900
                                            : FontWeight.normal,
                                      ),
                                    ),
                                    trailing: isSelected
                                        ? const Icon(Icons.check_circle,
                                            color: Colors.green)
                                        : null,
                                    onTap: () {
                                      Navigator.pop(dialogCtx);
                                      appData.setSelectedClass(className);
                                    },
                                  );
                                },
                              ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: const Text('Cancel'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final appData = context.watch<AppDataProvider>();

    final filteredEntries = appData.timetableEntries
        .where((entry) => entry.day == selectedDay)
        .toList();

    // Sort entries chronologically by start time
    filteredEntries.sort((a, b) =>
        _timeToMinutes(a.startTime).compareTo(_timeToMinutes(b.startTime)));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Timetable'),
        actions: [
          IconButton(
            tooltip: 'Sync KFUEIT Timetable',
            icon: appData.isSyncingTimetable
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: NeoTheme.stroke,
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.refresh),
            onPressed: appData.isSyncingTimetable
                ? null
                : () {
                    appData.syncKfueitTimetable(forceRefresh: true);
                  },
          ),
        ],
      ),
      body: Column(
        children: [
          // KFUEIT Sync & Active Section Status Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: NeoTheme.surface,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.class_outlined,
                              size: 16, color: NeoTheme.stroke),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              appData.selectedClass.isEmpty
                                  ? 'No Class Selected'
                                  : 'Class: ${appData.selectedClass}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        appData.timetableSyncError != null
                            ? appData.timetableSyncError!
                            : _formatSyncTime(appData.timetableLastSyncedAt),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: appData.timetableSyncError != null
                              ? Colors.orange.shade900
                              : Colors.grey[700],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: appData.isSyncingTimetable
                      ? null
                      : () => _showClassPickerDialog(context, appData),
                  icon: appData.isSyncingTimetable
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: NeoTheme.stroke,
                          ),
                        )
                      : const Icon(Icons.swap_horiz, size: 16),
                  label: Text(appData.isSyncingTimetable
                      ? 'Syncing...'
                      : (appData.selectedClass.isEmpty
                          ? 'Select Class'
                          : 'Change Class')),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    side: const BorderSide(color: NeoTheme.stroke, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 2, thickness: 2, color: NeoTheme.stroke),

          // Unset Class Prompt State
          if (appData.selectedClass.isEmpty)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Center(
                  child: NeoCard(
                    backgroundColor: NeoTheme.yellow.withValues(alpha: 0.3),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.school_outlined,
                          size: 64,
                          color: NeoTheme.stroke,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Select Your KFUEIT Section',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          appData.timetableSyncError ??
                              'Please select your class/section to load your timetable automatically.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, color: Colors.grey[800]),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          onPressed: appData.isSyncingTimetable
                              ? null
                              : () =>
                                  _showClassPickerDialog(context, appData),
                          icon: appData.isSyncingTimetable
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: NeoTheme.stroke,
                                  ),
                                )
                              : const Icon(Icons.touch_app),
                          label: Text(appData.isSyncingTimetable
                              ? 'Syncing Classes...'
                              : 'Select Class / Section'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: NeoTheme.yellow,
                            foregroundColor: NeoTheme.stroke,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else ...[
            // Day Filter Chips
            SizedBox(
              height: 60,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: days.length,
                itemBuilder: (context, index) {
                  final day = days[index];
                  final isSelected = day == selectedDay;

                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: ChoiceChip(
                      label: Text(day),
                      selected: isSelected,
                      selectedColor: NeoTheme.yellow,
                      labelStyle: TextStyle(
                        color: NeoTheme.stroke,
                        fontWeight:
                            isSelected ? FontWeight.w900 : FontWeight.bold,
                      ),
                      side: const BorderSide(
                          color: NeoTheme.stroke, width: 2),
                      onSelected: (bool selected) {
                        if (selected) {
                          setState(() {
                            selectedDay = day;
                          });
                        }
                      },
                    ),
                  );
                },
              ),
            ),
            const Divider(height: 2, thickness: 2, color: NeoTheme.stroke),

            // Timetable Schedule View wrapped in RefreshIndicator
            Expanded(
              child: RefreshIndicator(
                onRefresh: () =>
                    appData.syncKfueitTimetable(forceRefresh: true),
                child: filteredEntries.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(height: 100),
                          Center(
                            child: Text(
                              'No classes scheduled for this day.',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.black54,
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 88.0),
                        itemCount: filteredEntries.length,
                        itemBuilder: (context, index) {
                          final entry = filteredEntries[index];

                          return NeoCard(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.courseName,
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.schedule,
                                            size: 16,
                                            color: NeoTheme.stroke,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '${entry.startTime} - ${entry.endTime}',
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.location_on_outlined,
                                            size: 16,
                                            color: NeoTheme.stroke,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              'Room: ${entry.room}',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 14,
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
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.red,
                                  ),
                                  onPressed: () async {
                                    final provider =
                                        context.read<AppDataProvider>();
                                    final notifId = NotificationService.instance
                                        .getClassNotificationId(entry.id);
                                    await NotificationService.instance
                                        .cancelNotification(notifId);

                                    provider.deleteTimetableEntry(entry.id);
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'timetable_fab',
        onPressed: () async {
          final provider = context.read<AppDataProvider>();
          final newEntry = await Navigator.push<TimetableEntry>(
            context,
            MaterialPageRoute(
              builder: (context) => const AddClassScreen(),
            ),
          );

          if (newEntry != null) {
            provider.addTimetableEntry(newEntry);

            final notidId = NotificationService.instance
                .getClassNotificationId(newEntry.id);
            await NotificationService.instance.scheduleClassReminder(
              id: notidId,
              courseName: newEntry.courseName,
              day: newEntry.day,
              startTime: newEntry.startTime,
              room: newEntry.room,
            );
          }
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}
