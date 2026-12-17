import 'package:sky_core/sky_core.dart';

import 'chat_routes.dart';
import 'json_response.dart';
import 'request_body.dart';

RouteGroup settingsRoutes(SkyBackend backend) => (request) async {
      final path = request.url.pathSegments;
      if (path.length != 2 || path[0] != 'api' || path[1] != 'settings') {
        return null;
      }
      switch (request.method) {
        case 'GET':
          return jsonResponse(200, (await backend.loadSettings()).toJson());
        case 'PATCH':
          final body = await readJsonObject(request);
          final settings = await backend.patchSettings(
            theme: optionalString(body, 'theme'),
            model: optionalString(body, 'model'),
          );
          return jsonResponse(200, settings.toJson());
        default:
          return null;
      }
    };
