// Writes ../../contract/contract.json from the core's wire contract.
// `dart run tool/export_contract.dart --check` exits 1 when the file is stale.
import 'dart:convert';
import 'dart:io';

import 'package:sky_core/sky_core.dart';

void main(List<String> args) {
  final file = File('../../contract/contract.json');
  final next = '${const JsonEncoder.withIndent('  ').convert(contractJson())}\n';
  final current = file.existsSync() ? file.readAsStringSync() : null;
  if (args.contains('--check')) {
    if (current != next) {
      stderr.writeln('contract/contract.json is stale: run `just gen`.');
      exitCode = 1;
    }
    return;
  }
  file.parent.createSync(recursive: true);
  if (current != next) file.writeAsStringSync(next);
  stdout.writeln('contract/contract.json ${current == next ? 'unchanged' : 'written'}');
}
