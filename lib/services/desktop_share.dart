import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// The desktop (Excel) version of the scenario clock, bundled in the app so it
/// can be sent to the main classroom computer by email, Teams, Drive, etc.
class DesktopWorkbook {
  static const asset = 'assets/desktop/IMT-Scenario-Clock.xlsm';
  static const fileName = 'IMT Scenario Clock.xlsm';
  static const mimeType = 'application/vnd.ms-excel.sheet.macroEnabled.12';

  static const instructions =
      'IMT Scenario Clock for Excel (Windows).\n\n'
      '1. Save the attached file to the computer that drives the projector.\n'
      '2. Right-click it > Properties > tick Unblock > OK (Windows blocks macros in downloaded files).\n'
      '3. Open it and click Enable Content.\n'
      '4. Coaches tap JOIN in the IMT Scenario Clock app and scan the QR code beside the scenario clock.';

  /// Opens the system share sheet with the workbook attached. [origin] is the
  /// button's position, used by iPad to anchor the share popover.
  static Future<ShareResultStatus> share({Rect? origin}) async {
    final data = await rootBundle.load(asset);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
    final result = await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: mimeType, name: fileName)],
      subject: 'IMT Scenario Clock for Excel',
      text: instructions,
      sharePositionOrigin: origin,
    ));
    return result.status;
  }
}
