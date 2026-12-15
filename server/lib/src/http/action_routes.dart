import '../application/action_service.dart';
import 'chat_routes.dart';
import 'json_response.dart';
import 'request_body.dart';

RouteGroup actionRoutes(ActionService service) => (request) async {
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
      final result = path[3] == 'confirm'
          ? await service.confirm(id)
          : await service.cancel(id);
      return jsonResponse(200, result);
    };
