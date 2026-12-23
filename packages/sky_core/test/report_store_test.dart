import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core_infra.dart';

void main() {
  late Directory temp;
  late Directory reports;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('report_store_test');
    reports = Directory('${temp.path}/reports');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test('slug enforces .html and neutralizes path traversal', () {
    expect(ReportStore.slug('December Money.html'), 'december-money.html');
    expect(ReportStore.slug('report'), 'report.html');
    expect(ReportStore.slug('../../etc/passwd.html'), 'etc-passwd.html');
    expect(ReportStore.slug('My Report (final) v2.HTML'),
        'my-report-final-v2.html');
    expect(() => ReportStore.slug('!!!'), throwsArgumentError);
    expect(() => ReportStore.slug(''), throwsArgumentError);
  });

  test('write creates the slugified file inside the reports dir',
      () async {
    final store = ReportStore(reports);
    final file = await store.write(
      '../../evil.html',
      '<html><body><h1>Hi</h1></body></html>',
    );
    expect(file.uri.pathSegments.last, 'evil.html');
    expect(file.path, startsWith(reports.path));
    expect(await file.readAsString(),
        '<html><body><h1>Hi</h1></body></html>');
    // Nothing escaped the directory.
    expect(File('${temp.path}/evil.html').existsSync(), isFalse);
  });

  test('sanitize strips scripts, handlers, javascript: URLs and embeds',
      () async {
    final store = ReportStore(reports);
    const dirty = '<html><head>'
        '<script>alert(1)</script>'
        '<link rel="stylesheet" href="http://evil.example/x.css">'
        '<meta http-equiv="refresh" content="0;url=http://evil.example">'
        '</head><body onload="steal()">'
        '<iframe src="http://evil.example"></iframe>'
        '<a href="javascript:alert(2)" onclick="evil()">x</a>'
        '<p onclick=alert(3)>hello</p>'
        '</body></html>';
    final file = await store.write('r.html', dirty);
    final clean = await file.readAsString();
    expect(clean.contains('<script'), isFalse);
    expect(clean.contains('alert(1)'), isFalse);
    expect(clean.contains('<link'), isFalse);
    expect(clean.contains('<meta'), isFalse);
    expect(clean.contains('<iframe'), isFalse);
    expect(clean.contains('onload'), isFalse);
    expect(clean.contains('onclick'), isFalse);
    expect(clean.contains('javascript:'), isFalse);
    // Innocent content survives.
    expect(clean, contains('<p>hello</p>'));
    expect(
      clean.contains('<a href="">x</a>') || clean.contains('>x</a>'),
      isTrue,
    );
  });

  test('sanitize keeps <meta charset> but strips refresh metas',
      () async {
    final store = ReportStore(reports);
    final file = await store.write('r.html',
        '<head><meta charset="UTF-8">'
        '<meta http-equiv="refresh" content="0;url=http://evil.example">'
        '</head><body><p>₹500</p></body>');
    final clean = await file.readAsString();
    expect(clean, contains('<meta charset="UTF-8">'));
    expect(clean.contains('http-equiv'), isFalse);
    expect(clean, contains('₹500'));
  });

  test('resolve returns null for missing reports', () async {
    final store = ReportStore(reports);
    expect(await store.resolve('nope.html'), isNull);
    await store.write('yes.html', '<p>hi</p>');
    final resolved = await store.resolve('YES');
    expect(resolved, isNotNull);
    expect(resolved!.uri.pathSegments.last, 'yes.html');
  });

  test('open reports errors without spawning a browser', () async {
    final store = ReportStore(reports);
    // Missing file.
    expect(await store.open('missing.html'),
        'no report named "missing.html"');
    // Unusable name.
    final badName = await store.open('!!!');
    expect(badName, contains('letters or digits'));
  });
}
