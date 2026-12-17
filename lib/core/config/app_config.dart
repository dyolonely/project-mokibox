class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    required this.zitadelIssuerUrl,
    required this.zitadelNativeClientId,
    required this.zitadelApplicationId,
    required this.zitadelApiClientId,
    required this.oidcApiProjectId,
    required this.zitadelRedirectUri,
    this.matrixHomeserverUrl = 'https://chat.mokibox.my.id',
    this.matrixServerName = 'chat.mokibox.my.id',
    this.matrixSsoRedirectUri = 'io.mokibox.matrix://callback',
    this.matrixSsoIdpId = '401542301094051843',
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
    apiBaseUrl: String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'https://api.mokibox.my.id',
    ),
    zitadelIssuerUrl: String.fromEnvironment(
      'OIDC_ISSUER_URL',
      defaultValue: String.fromEnvironment(
        'ZITADEL_ISSUER_URL',
        defaultValue: 'https://auth.mokibox.my.id',
      ),
    ),
    zitadelNativeClientId: String.fromEnvironment(
      'OIDC_CLIENT_ID',
      defaultValue: String.fromEnvironment(
        'ZITADEL_NATIVE_CLIENT_ID',
        defaultValue: '392157075377090563',
      ),
    ),
    zitadelApplicationId: String.fromEnvironment(
      'OIDC_APPLICATION_ID',
      defaultValue: String.fromEnvironment(
        'ZITADEL_APPLICATION_ID',
        defaultValue: '392157075377025027',
      ),
    ),
    zitadelApiClientId: String.fromEnvironment(
      'OIDC_API_CLIENT_ID',
      defaultValue: String.fromEnvironment(
        'ZITADEL_API_CLIENT_ID',
        defaultValue: '392147271896133635',
      ),
    ),
    oidcApiProjectId: String.fromEnvironment(
      'OIDC_API_PROJECT_ID',
      defaultValue: String.fromEnvironment(
        'OIDC_PROJECT_ID',
        defaultValue: String.fromEnvironment(
          'ZITADEL_PROJECT_ID',
          defaultValue: '392147270604222467',
        ),
      ),
    ),
    zitadelRedirectUri: String.fromEnvironment(
      'OIDC_REDIRECT_URL',
      defaultValue: String.fromEnvironment(
        'ZITADEL_REDIRECT_URI',
        defaultValue: 'io.mokibox:/oauthredirect',
      ),
    ),
    matrixHomeserverUrl: String.fromEnvironment(
      'MATRIX_HOMESERVER_URL',
      defaultValue: 'https://chat.mokibox.my.id',
    ),
    matrixServerName: String.fromEnvironment(
      'MATRIX_SERVER_NAME',
      defaultValue: 'chat.mokibox.my.id',
    ),
    matrixSsoRedirectUri: String.fromEnvironment(
      'MATRIX_SSO_REDIRECT_URI',
      defaultValue: 'io.mokibox.matrix://callback',
    ),
    matrixSsoIdpId: String.fromEnvironment(
      'MATRIX_SSO_IDP_ID',
      defaultValue: '401542301094051843',
    ),
  );

  final String apiBaseUrl;
  final String zitadelIssuerUrl;
  final String zitadelNativeClientId;
  final String zitadelApplicationId;
  final String zitadelApiClientId;
  final String oidcApiProjectId;
  final String zitadelRedirectUri;
  final String matrixHomeserverUrl;
  final String matrixServerName;
  final String matrixSsoRedirectUri;
  final String matrixSsoIdpId;
}
