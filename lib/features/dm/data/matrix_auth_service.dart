import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

abstract interface class MatrixAuthService {
  Future<String> authenticateSso({
    required String ssoUrl,
    required String callbackUrlScheme,
  });
}

class FlutterWebAuthMatrixAuthService implements MatrixAuthService {
  const FlutterWebAuthMatrixAuthService();

  @override
  Future<String> authenticateSso({
    required String ssoUrl,
    required String callbackUrlScheme,
  }) async {
    final resultUrl = await FlutterWebAuth2.authenticate(
      url: ssoUrl,
      callbackUrlScheme: callbackUrlScheme,
    );
    final token = Uri.parse(resultUrl).queryParameters['loginToken'];
    if (token == null || token.trim().isEmpty) {
      throw StateError(
        'Server Matrix tidak mengembalikan loginToken setelah autentikasi SSO.',
      );
    }
    return token.trim();
  }
}
