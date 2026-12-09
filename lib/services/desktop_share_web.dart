import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

/// Web version: the workbook is a file beside the web app, so "share"
/// opens it for download.
class DesktopWorkbook {
  static const asset = 'assets/desktop/IMT-Scenario-Clock.xlsm';
  static const fileName = 'IMT Scenario Clock.xlsm';

  static Uri get url => Uri.base.resolve('assets/$asset');

  static Future<void> share({Rect? origin}) async {
    await launchUrl(url, webOnlyWindowName: '_blank');
  }
}
