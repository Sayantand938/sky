import 'package:sky_server/src/infrastructure/database_query_tool.dart';
import 'package:test/test.dart';

void main() {
  test('query_data and describe_schema descriptions defer to schema summary',
      () {
    final tools = DatabaseQueryTools(path: 'unused.db').tools;
    String description(String name) =>
        tools.firstWhere((tool) => tool.name == name).description;

    expect(
      description('query_data'),
      contains(
        'The schema is in the system prompt; call describe_schema only if '
        'you need columns or indexes not listed there.',
      ),
    );
    expect(
      description('query_data'),
      isNot(contains('Use describe_schema first')),
    );
    expect(
      description('describe_schema'),
      contains('schema summary in the system prompt is insufficient'),
    );
    expect(
      description('describe_schema'),
      isNot(contains('Use this before writing')),
    );
  });
}
