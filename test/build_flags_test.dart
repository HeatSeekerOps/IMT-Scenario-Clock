import 'package:flutter_test/flutter_test.dart';
import 'package:imt_scenario_clock/core/build_flags.dart';

void main() {
  test('time sync is on unless turned off with --dart-define', () {
    expect(kTimeSync, isTrue);
  });
}
