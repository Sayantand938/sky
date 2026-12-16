import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sky_core/sky_core.dart';

import '../data/sky_api.dart';

/// Opens the shared embedded core using app-support paths from path_provider.
///
/// Timezone rule: the core stores timestamps in UTC and uses the device's
/// local zone for snapshot day boundaries (no TZ env override on desktop).
Future<SkyBackend> openSkyBackend() async {
  final support = await getApplicationSupportDirectory();
  await support.create(recursive: true);
  final documents = Directory('${support.path}/documents');
  await documents.create(recursive: true);
  return SkyBootstrap.open(
    dbFile: '${support.path}/sky.db',
    documentsDir: documents.path,
    runLog: '${support.path}/runs.log',
    log: (line) => debugPrint(line),
    onUnexpectedError: (error, stack) {
      debugPrint('stream error: $error\n$stack');
    },
  );
}

/// Convenience opener for the app shell.
Future<SkyApi> openSkyApi() async => SkyBackendApi(await openSkyBackend());
