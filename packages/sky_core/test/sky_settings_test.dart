import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';

void main() {
  test('defaults: no key, Nano 5', () {
    const s = SkySettings.defaults;
    expect(s.apiKey, '');
    expect(s.model, SkyModel.nano5);
  });

  test('supported models map to exact API ids and labels', () {
    expect(SkyModel.flash5.id, 'mistral-5-flash');
    expect(SkyModel.nano5.id, 'mistral-5-nano');
    expect(SkyModel.flash5.label, 'Mistral Flash 5');
    expect(SkyModel.nano5.label, 'Mistral Nano 5');
    expect(SkyModel.defaultId, 'mistral-5-nano');
    // Only these two are supported.
    expect(SkyModel.values.length, 2);
  });

  test('fromId accepts ids and enum names, rejects unknown', () {
    expect(SkyModel.fromId('mistral-5-flash'), SkyModel.flash5);
    expect(SkyModel.fromId('mistral-5-nano'), SkyModel.nano5);
    expect(SkyModel.fromId('flash5'), SkyModel.flash5);
    expect(SkyModel.fromId('nano5'), SkyModel.nano5);
    expect(SkyModel.fromId('mistral-5-0-flash'), isNull);
    expect(SkyModel.fromId('gpt-4'), isNull);
  });

  test('copyWith updates only the given fields', () {
    const s = SkySettings(apiKey: 'k');
    final c = s.copyWith(model: SkyModel.flash5);
    expect(c.apiKey, 'k');
    expect(c.model, SkyModel.flash5);
    expect(s.model, SkyModel.nano5); // original untouched
  });
}
