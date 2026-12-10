/// 인증 헤더 없이 보내는 호출. `openapi.yaml`에서 `security: []`인 operationId와 같아야 한다(V3).
public enum PublicOperations {
    public static let ids: Set<String> = [
        Operations.authLogin.id,
        Operations.authGuest.id,
        Operations.authRefresh.id,
        Operations.appConfigGet.id,
    ]
}
