class User {
  final int? id;
  final String nama;
  final String username;
  final String email;
  final String passwordHash;
  final String salt;

  const User({
    this.id,
    required this.nama,
    required this.username,
    required this.email,
    this.passwordHash = 'server_jwt',
    this.salt = 'server_jwt',
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'nama': nama.trim(),
      'username': username.toLowerCase().trim(),
      'email': email.toLowerCase().trim(),
      'password_hash': passwordHash,
      'salt': salt,
    };
  }

  factory User.fromMap(Map<String, dynamic> map) {
    final rawEmail = (map['email'] as String? ?? '').toLowerCase().trim();
    final rawUsername = (map['username'] as String?)?.toLowerCase().trim();
    final fallbackUsername =
        rawEmail.contains('@') ? rawEmail.split('@').first : rawEmail;

    return User(
      id: (map['id'] as num?)?.toInt(),
      nama: (map['nama'] as String? ?? '').trim(),
      username: (rawUsername != null && rawUsername.isNotEmpty)
          ? rawUsername
          : fallbackUsername,
      email: rawEmail,
      passwordHash: (map['password_hash'] as String?) ?? 'server_jwt',
      salt: (map['salt'] as String?) ?? 'server_jwt',
    );
  }

  factory User.fromApiJson(Map<String, dynamic> json) => User.fromMap(json);

  User copyWith({
    int? id,
    String? nama,
    String? username,
    String? email,
    String? passwordHash,
    String? salt,
  }) {
    return User(
      id: id ?? this.id,
      nama: nama ?? this.nama,
      username: username ?? this.username,
      email: email ?? this.email,
      passwordHash: passwordHash ?? this.passwordHash,
      salt: salt ?? this.salt,
    );
  }
}
