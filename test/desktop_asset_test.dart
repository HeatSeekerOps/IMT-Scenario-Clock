import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:imt_scenario_clock/services/desktop_share.dart';

void main() {
  test('bundled Excel workbook is a macro-enabled workbook with its VBA project', () {
    final f = File(DesktopWorkbook.asset);
    expect(f.existsSync(), isTrue, reason: 'asset missing: ${DesktopWorkbook.asset}');
    final bytes = f.readAsBytesSync();
    // ZIP container
    expect(bytes.sublist(0, 2), [0x50, 0x4B]);
    final text = String.fromCharCodes(bytes);
    expect(text.contains('xl/vbaProject.bin'), isTrue);
    expect(text.contains('xl/workbook.xml'), isTrue);
  });

  test('pubspec declares the asset', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains(DesktopWorkbook.asset));
  });
}
