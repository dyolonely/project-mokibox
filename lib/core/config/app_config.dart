class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    required this.zitadelIssuerUrl,
    required this.zitadelNativeClientId,
    required this.zitadelApiClientId,
    required this.oidcApiProjectId,
    required this.zitadelRedirectUri,
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
    apiBaseUrl: String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'https://mokiboxapi.binery.my.id',
    ),
    zitadelIssuerUrl: String.fromEnvironment(
      'OIDC_ISSUER_URL',
      defaultValue: String.fromEnvironment(
        'ZITADEL_ISSUER_URL',
        defaultValue: 'https://auth.binery.my.id',
      ),
    ),
    zitadelNativeClientId: String.fromEnvironment(
      'OIDC_CLIENT_ID',
      defaultValue: String.fromEnvironment(
        'ZITADEL_NATIVE_CLIENT_ID',
        defaultValue: '390946534633611267',
      ),
    ),
    zitadelApiClientId: String.fromEnvironment(
      'OIDC_API_CLIENT_ID',
      defaultValue: String.fromEnvironment(
        'ZITADEL_API_CLIENT_ID',
        defaultValue: '390099117034020867',
      ),
    ),
    oidcApiProjectId: String.fromEnvironment(
      'OIDC_API_PROJECT_ID',
      defaultValue: String.fromEnvironment(
        'OIDC_PROJECT_ID',
        defaultValue: String.fromEnvironment(
          'ZITADEL_PROJECT_ID',
          defaultValue: '390099117033955331',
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
  );

  final String apiBaseUrl;
  final String zitadelIssuerUrl;
  final String zitadelNativeClientId;
  final String zitadelApiClientId;
  final String oidcApiProjectId;
  final String zitadelRedirectUri;
}
