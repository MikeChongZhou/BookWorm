import 'package:flutter_test/flutter_test.dart';
import 'package:llamadart/bookworm_cpu_governor.dart';

void main() {
  test(
    'whole-process accounting includes speech CPU during throttle waits',
    () {
      final budget = ProcessCpuBudget();
      var wall = 0, cpu = 0;
      budget.delayMicros(wall, cpu);
      for (var i = 0; i < 400; i++) {
        for (var n = 0; n < 100; n++) {
          final delay = budget.delayMicros(wall, cpu);
          if (delay == 0) break;
          final step = delay.clamp(1, 50000);
          wall += step;
          cpu += (step * .10).round(); // simultaneous speech work
        }
        wall += 50000;
        cpu += 55000; // inference + speech
        budget.delayMicros(wall, cpu);
      }
      expect(wall, greaterThan(40000000));
      expect(cpu / wall, lessThan(.43));
    },
  );
  test(
    'reset does not charge foreground CPU against the background window',
    () {
      final budget = ProcessCpuBudget();
      budget.delayMicros(0, 0);
      expect(budget.delayMicros(100000, 100000), greaterThan(0));
      budget.reset();
      expect(budget.delayMicros(100000, 100000), 0);
    },
  );
  test(
    'window cannot spend all 60-second CPU allowance in an initial burst',
    () {
      final budget = ProcessCpuBudget();
      budget.delayMicros(0, 0);
      expect(budget.delayMicros(500000, 500000), greaterThan(600000));
    },
  );
}
