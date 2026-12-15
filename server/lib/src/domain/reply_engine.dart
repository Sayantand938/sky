abstract interface class ReplyEngine {
  String replyTo(String message);
}

class PingPongReplyEngine implements ReplyEngine {
  const PingPongReplyEngine();

  static const String pong = 'pong';
  static const String hint = 'Try sending ping.';

  @override
  String replyTo(String message) =>
      message.trim().toLowerCase() == 'ping' ? pong : hint;
}
