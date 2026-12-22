import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uni_partner/models/timetable_model.dart';

class KfueitTimetableResult {
  final List<TimetableEntry> entries;
  final List<String> availableClasses;
  final DateTime? lastSyncedAt;
  final bool isFromCache;
  final String? errorMessage;

  KfueitTimetableResult({
    required this.entries,
    required this.availableClasses,
    this.lastSyncedAt,
    this.isFromCache = false,
    this.errorMessage,
  });
}

class KfueitTimetableService {
  KfueitTimetableService._();
  static final KfueitTimetableService instance = KfueitTimetableService._();

  static const String _hostedUrl =
      'https://mns-developer.github.io/kfueit-timetable.github.io/';
  static const String _rawPayloadKey = 'kfueit_timetable_raw';
  static const String _lastSyncedKey = 'kfueit_timetable_last_synced';
  static const String _selectedClassKey = 'kfueit_selected_class';

  /// Normalizes class strings by stripping hyphens, underscores, and spaces.
  String _normalizeClassName(String name) {
    return name.toUpperCase().replaceAll(RegExp(r'[\s\-_]'), '');
  }

  /// Converts time string to minutes since midnight for chronological sorting.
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

  /// Evaluates whether a daily sync is required based on a 6:00 AM local time cutoff.
  bool shouldAutoSync(DateTime now, DateTime? lastSyncedAt) {
    if (lastSyncedAt == null) return true;

    final today6Am = DateTime(now.year, now.month, now.day, 6, 0);

    // If current time is past 6:00 AM today and last sync was before today's 6:00 AM
    if (now.isAfter(today6Am) && lastSyncedAt.isBefore(today6Am)) {
      return true;
    }

    // Fallback if 24+ hours have elapsed
    if (now.difference(lastSyncedAt).inHours >= 24) {
      return true;
    }

    return false;
  }

  /// Fetches or retrieves cached KFUEIT timetable data for the target class/section.
  Future<KfueitTimetableResult> getTimetableForClass({
    required String targetClass,
    bool forceRefresh = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();

    final lastSyncedMillis = prefs.getInt(_lastSyncedKey);
    final lastSyncedAt = lastSyncedMillis != null
        ? DateTime.fromMillisecondsSinceEpoch(lastSyncedMillis)
        : null;

    final cachedRaw = prefs.getString(_rawPayloadKey);
    final needsSync = forceRefresh ||
        cachedRaw == null ||
        cachedRaw.isEmpty ||
        shouldAutoSync(now, lastSyncedAt);

    Map<String, dynamic>? classTables;
    bool isFromCache = false;
    String? errorMessage;
    DateTime? effectiveSyncTime = lastSyncedAt;

    if (needsSync) {
      try {
        final response = await http
            .get(Uri.parse(_hostedUrl))
            .timeout(const Duration(seconds: 45));

        if (response.statusCode == 200) {
          final html = response.body;
          final classTablesIndex = html.indexOf('const classTables =');

          if (classTablesIndex != -1) {
            final jsonStart = html.indexOf('{', classTablesIndex);
            final teacherTablesIndex =
                html.indexOf('const teacherTables =', jsonStart);

            String jsonStr = '';
            if (teacherTablesIndex != -1) {
              jsonStr = html
                  .substring(jsonStart, html.lastIndexOf(';', teacherTablesIndex))
                  .trim();
            } else {
              jsonStr = html
                  .substring(jsonStart, html.indexOf(';', jsonStart + 1000))
                  .trim();
            }

            classTables = jsonDecode(jsonStr) as Map<String, dynamic>;
            effectiveSyncTime = now;

            // Save payload and timestamp to SharedPreferences
            await prefs.setString(_rawPayloadKey, jsonStr);
            await prefs.setInt(_lastSyncedKey, now.millisecondsSinceEpoch);
          } else {
            errorMessage = 'Could not locate timetable dataset in page.';
          }
        } else {
          errorMessage = 'Server returned HTTP ${response.statusCode}';
        }
      } catch (e) {
        debugPrint('KFUEIT timetable network fetch error: $e');
        errorMessage = 'Offline / Network error';
      }
    }

    // Fallback to cached payload if network request failed or auto-sync not needed
    if (classTables == null && cachedRaw != null && cachedRaw.isNotEmpty) {
      try {
        classTables = jsonDecode(cachedRaw) as Map<String, dynamic>;
        isFromCache = true;
      } catch (e) {
        debugPrint('Error parsing cached timetable payload: $e');
      }
    }

    if (classTables == null) {
      return KfueitTimetableResult(
        entries: [],
        availableClasses: [],
        lastSyncedAt: lastSyncedAt,
        isFromCache: true,
        errorMessage: errorMessage ?? 'No cached timetable available.',
      );
    }

    final availableClasses = classTables.keys.toList()..sort();

    List<TimetableEntry> entries = [];
    if (targetClass.trim().isNotEmpty) {
      final targetNorm = _normalizeClassName(targetClass);

      // Match selected class string with normalized hyphens and spaces
      final matchedKey = availableClasses.firstWhere(
        (c) => _normalizeClassName(c) == targetNorm,
        orElse: () => '',
      );

      if (matchedKey.isNotEmpty) {
        final tableHtml = classTables[matchedKey] as String;
        entries = _parseHtmlTableWithRowSpan(matchedKey, tableHtml);
      }
    }

    return KfueitTimetableResult(
      entries: entries,
      availableClasses: availableClasses,
      lastSyncedAt: effectiveSyncTime,
      isFromCache: isFromCache,
      errorMessage: errorMessage,
    );
  }

  /// Parses HTML timetable grid accounting for rowspan attributes and timing ranges.
  List<TimetableEntry> _parseHtmlTableWithRowSpan(
      String className, String tableHtml) {
    final List<TimetableEntry> entries = [];
    final days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];

    // Parse tbody rows
    final trRegex = RegExp(r'<tr[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final trMatches = trRegex.allMatches(tableHtml);

    // Active rowspan occupancy tracker for day columns 1..7
    final activeRowSpans = List<int>.filled(8, 0);

    for (final trMatch in trMatches) {
      final trContent = trMatch.group(1) ?? '';

      // Skip header row or title row
      if (trContent.contains('class="time_table_heading"') ||
          trContent.contains('colspan=')) {
        continue;
      }

      // Extract row's fallback timeside cell time e.g. <td class="timeside"><p>09:00</p></td>
      String rowFallbackTime = '09:00';
      final timesideMatch =
          RegExp(r'<td[^>]*class="[^"]*timeside[^"]*"[^>]*>([\s\S]*?)</td>',
                  caseSensitive: false)
              .firstMatch(trContent);
      if (timesideMatch != null) {
        final rawTimeside = timesideMatch.group(1) ?? '';
        final cleanTimeside =
            rawTimeside.replaceAll(RegExp(r'<[^>]*>'), '').trim();
        final match =
            RegExp(r'(\d{1,2}:\d{2})').firstMatch(cleanTimeside);
        if (match != null) {
          rowFallbackTime = match.group(1)!;
        }
      }

      // Decrement active rowSpans for current row
      for (int col = 1; col <= 7; col++) {
        if (activeRowSpans[col] > 0) {
          activeRowSpans[col]--;
        }
      }

      final tdRegex =
          RegExp(r'<td([^>]*)>([\s\S]*?)</td>', caseSensitive: false);
      final tdMatches = tdRegex.allMatches(trContent);

      int currentFreeCol = 1;

      for (final tdMatch in tdMatches) {
        final attrs = tdMatch.group(1) ?? '';
        final cellContent = tdMatch.group(2) ?? '';

        // Skip timeside cell (<td class="timeside">)
        if (attrs.contains('class="timeside"') ||
            attrs.contains("class='timeside'")) {
          continue;
        }

        // Advance to next unoccupied day column index
        while (currentFreeCol <= 7 && activeRowSpans[currentFreeCol] > 0) {
          currentFreeCol++;
        }

        if (currentFreeCol > 7) break;

        // Check for rowspan attribute e.g. rowspan="2"
        int rowSpanVal = 1;
        final rowspanMatch =
            RegExp(r'rowspan="?(\d+)"?', caseSensitive: false)
                .firstMatch(attrs);
        if (rowspanMatch != null) {
          rowSpanVal = int.tryParse(rowspanMatch.group(1) ?? '1') ?? 1;
        }

        if (rowSpanVal > 1) {
          activeRowSpans[currentFreeCol] = rowSpanVal;
        }

        final dayName = days[currentFreeCol - 1];

        // Parse course details if cell contains class details
        if (attrs.contains('lightgreen') || cellContent.contains('<br')) {
          final cleanText = cellContent
              .replaceAll('&nbsp;', ' ')
              .replaceAll('&amp;', '&')
              .replaceAll(RegExp(r'<span[^>]*>[\s\S]*?</span>'), '')
              .trim();

          final parts = cleanText
              .split(RegExp(r'<br\s*/?>', caseSensitive: false))
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();

          if (parts.length >= 2) {
            final subject = parts[0];
            final room = parts.length >= 4
                ? parts[2]
                : (parts.length == 3 ? parts[1] : '');

            // Extract time range using regex (\d{1,2}:\d{2})\s*-\s*(\d{1,2}:\d{2})
            String startTimeRaw = rowFallbackTime;
            String endTimeRaw = '';

            final timeRangeMatch = RegExp(
                    r'(\d{1,2}:\d{2})\s*-\s*(\d{1,2}:\d{2})')
                .firstMatch(cleanText);

            if (timeRangeMatch != null) {
              startTimeRaw = timeRangeMatch.group(1)!;
              endTimeRaw = timeRangeMatch.group(2)!;
            } else {
              // Fallback duration: 1.5 hours
              final parts = rowFallbackTime.split(':');
              if (parts.length == 2) {
                int h = int.parse(parts[0]);
                int m = int.parse(parts[1]) + 90;
                h += m ~/ 60;
                m = m % 60;
                endTimeRaw =
                    '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
              }
            }

            String startTime = _format24To12(startTimeRaw);
            String endTime = _format24To12(endTimeRaw);

            final entryId =
                'kfueit_${className}_${dayName}_${startTime}_$room'
                    .replaceAll(RegExp(r'\s+'), '_');

            entries.add(
              TimetableEntry(
                id: entryId,
                courseName: subject,
                day: dayName,
                startTime: startTime,
                endTime: endTime,
                room: room.isEmpty ? 'TBA' : room,
              ),
            );
          }
        }

        currentFreeCol++;
      }
    }

    // Sort entries by day and chronological start time
    final dayOrder = {
      'Monday': 1,
      'Tuesday': 2,
      'Wednesday': 3,
      'Thursday': 4,
      'Friday': 5,
      'Saturday': 6,
      'Sunday': 7,
    };

    entries.sort((a, b) {
      final dayA = dayOrder[a.day] ?? 1;
      final dayB = dayOrder[b.day] ?? 1;
      if (dayA != dayB) return dayA.compareTo(dayB);
      return _timeToMinutes(a.startTime).compareTo(_timeToMinutes(b.startTime));
    });

    return entries;
  }

  /// Converts 24-hour "15:00" format to 12-hour "03:00 PM" string.
  String _format24To12(String raw) {
    try {
      final clean = raw.replaceAll(RegExp(r'<[^>]*>'), '').trim();
      final parts = clean.split(':');
      if (parts.length != 2) return raw;

      int hour = int.parse(parts[0]);
      int minute = int.parse(parts[1]);

      final period = hour >= 12 ? 'PM' : 'AM';
      if (hour > 12) hour -= 12;
      if (hour == 0) hour = 12;

      final hStr = hour.toString().padLeft(2, '0');
      final mStr = minute.toString().padLeft(2, '0');
      return '$hStr:$mStr $period';
    } catch (_) {
      return raw;
    }
  }

  // Selected Class Persistence Helpers
  Future<String?> getSavedSelectedClass() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_selectedClassKey);
  }

  Future<void> saveSelectedClass(String className) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedClassKey, className.trim());
  }

  Future<void> clearAllKfueitStorage() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_rawPayloadKey);
    await prefs.remove(_lastSyncedKey);
    await prefs.remove(_selectedClassKey);
  }
}
