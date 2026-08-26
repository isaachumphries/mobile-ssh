import 'ssh_auth_method.dart';

/// A server the user can connect to.
///
/// Serializable by construction with NO credential-shaped field: the only auth
/// data it carries is [SshAuthMethod], whose variants hold `CredentialRef`s
/// (opaque ids), never material. That is a type-level guarantee, not a convention.
final class ServerProfile {
  const ServerProfile({
    required this.id,
    required this.label,
    required this.host,
    required this.port,
    required this.username,
    required this.auth,
    this.terminalType = 'xterm-256color',
    this.environment = const {},
  });

  final String id;
  final String label;
  final String host;
  final int port;
  final String username;
  final SshAuthMethod auth;
  final String terminalType;
  final Map<String, String> environment;

  Map<String, Object?> toJson() => {
        'id': id,
        'label': label,
        'host': host,
        'port': port,
        'username': username,
        'auth': auth.toJson(),
        'terminalType': terminalType,
        'environment': environment,
      };

  factory ServerProfile.fromJson(Map<String, Object?> json) => ServerProfile(
        id: json['id']! as String,
        label: json['label']! as String,
        host: json['host']! as String,
        port: json['port']! as int,
        username: json['username']! as String,
        auth: SshAuthMethod.fromJson(
            (json['auth']! as Map).cast<String, Object?>()),
        terminalType: json['terminalType'] as String? ?? 'xterm-256color',
        environment:
            (json['environment'] as Map?)?.cast<String, String>() ?? const {},
      );
}
