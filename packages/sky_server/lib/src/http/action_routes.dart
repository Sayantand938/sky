import 'package:sky_core/sky_core.dart';
import 'chat_routes.dart';
import 'json_response.dart';
import 'request_body.dart';

RouteGroup actionRoutes(SkyBackend backend) => (request) async {
      final path = request.url.pathSegments;
      if (path.length != 4 ||
          path[0] != 'api' ||
          path[1] != 'actions' ||
          request.method != 'POST') {
        return null;
      }
      if (path[3] != 'confirm' && path[3] != 'cancel') return null;
      await readJsonObject(request);
      final id = path[2];
      final response = path[3] == 'confirm'
          ? await backend.confirmAction(id)
          : await backend.cancelAction(id);
      return jsonResponse(200, response.toJson());
    };
