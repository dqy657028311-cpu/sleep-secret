import 'package:flutter_test/flutter_test.dart';
import 'package:sleep_secret/domain/models/recording_schedule.dart';

void main() {
  group('RecordingSchedule', () {
    test('默认配置为 23:00 – 07:00，默认关闭、每天重复开启', () {
      const s = RecordingSchedule();

      expect(s.enabled, isFalse);
      expect(s.repeatDaily, isTrue);
      expect(s.formattedStart, '23:00');
      expect(s.formattedEnd, '07:00');
      expect(s.spansMidnight, isTrue);
      expect(s.isValidRange, isTrue);
      expect(s.windowDuration, const Duration(hours: 8));
    });

    test('跨零点区间：凌晨时刻命中前一天晚上开始的窗口', () {
      const s = RecordingSchedule(
        enabled: true,
        startMinutes: 23 * 60,
        endMinutes: 7 * 60,
      );

      final now = DateTime(2026, 10, 7, 1, 30);
      final w = s.currentOrNextWindow(now)!;

      expect(w.start, DateTime(2026, 10, 6, 23, 0));
      expect(w.end, DateTime(2026, 10, 7, 7, 0));
      expect(w.contains(now), isTrue);
    });

    test('跨零点区间：白天时刻返回当晚即将开始的窗口', () {
      const s = RecordingSchedule(
        enabled: true,
        startMinutes: 23 * 60,
        endMinutes: 7 * 60,
      );

      final now = DateTime(2026, 10, 7, 15, 0);
      final w = s.currentOrNextWindow(now)!;

      expect(w.start, DateTime(2026, 10, 7, 23, 0));
      expect(w.end, DateTime(2026, 10, 8, 7, 0));
      expect(w.contains(now), isFalse);
    });

    test('跨零点区间：恰好到达结束边界 07:00 时切到下一晚窗口', () {
      const s = RecordingSchedule(
        enabled: true,
        startMinutes: 23 * 60,
        endMinutes: 7 * 60,
      );

      final atEnd = DateTime(2026, 10, 7, 7, 0);
      final w = s.currentOrNextWindow(atEnd)!;

      expect(w.start, DateTime(2026, 10, 7, 23, 0));
      expect(w.end, DateTime(2026, 10, 8, 7, 0));
      expect(w.contains(atEnd), isFalse);
    });

    test('同日午睡区间：区间前、区间内、区间后都能正确解析', () {
      const s = RecordingSchedule(
        enabled: true,
        startMinutes: 13 * 60,
        endMinutes: 14 * 60 + 30,
        repeatDaily: false,
      );

      expect(s.spansMidnight, isFalse);
      expect(s.windowDuration, const Duration(hours: 1, minutes: 30));

      final before = s.currentOrNextWindow(DateTime(2026, 10, 7, 12, 10))!;
      expect(before.start, DateTime(2026, 10, 7, 13, 0));
      expect(before.contains(DateTime(2026, 10, 7, 12, 10)), isFalse);

      final inside = s.currentOrNextWindow(DateTime(2026, 10, 7, 13, 45))!;
      expect(inside.start, DateTime(2026, 10, 7, 13, 0));
      expect(inside.end, DateTime(2026, 10, 7, 14, 30));
      expect(inside.contains(DateTime(2026, 10, 7, 13, 45)), isTrue);

      final after = s.currentOrNextWindow(DateTime(2026, 10, 7, 16, 0))!;
      expect(after.start, DateTime(2026, 10, 8, 13, 0));
      expect(after.end, DateTime(2026, 10, 8, 14, 30));
    });

    test('起止时间相同时视为无效区间', () {
      const s = RecordingSchedule(
        enabled: true,
        startMinutes: 22 * 60,
        endMinutes: 22 * 60,
      );

      expect(s.isValidRange, isFalse);
      expect(s.windowDuration, Duration.zero);
      expect(s.currentOrNextWindow(DateTime(2026, 10, 7, 21, 0)), isNull);
    });
  });
}
