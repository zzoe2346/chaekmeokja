package com.chaekmeokja.common.crypto;

import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.interfaces.ECPrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.util.Base64;

/**
 * 애플 .p8 키(PKCS#8 EC P-256 PEM)를 읽는다. 애플 로그인과 APNs가 같은 키를 쓰므로 한곳에서 읽는다.
 * <p>
 * 환경 변수에는 키가 세 모양으로 들어올 수 있다: 실제 줄바꿈, 글자 그대로의 {@code \n}(역슬래시+n,
 * {@code ops/.env.example} 안내), 줄바꿈 없이 이은 한 줄. 셋 다 읽는다.
 */
public final class EcPrivateKeys {

    private EcPrivateKeys() {}

    /**
     * @throws GeneralSecurityException EC 키가 아니면
     * @throws IllegalArgumentException base64가 아니면
     */
    public static ECPrivateKey fromPem(String pem) throws GeneralSecurityException {
        String base64 = pem.replace("\\n", "")
                .replace("-----BEGIN PRIVATE KEY-----", "")
                .replace("-----END PRIVATE KEY-----", "")
                .replaceAll("\\s", "");
        return (ECPrivateKey) KeyFactory.getInstance("EC")
                .generatePrivate(new PKCS8EncodedKeySpec(Base64.getDecoder().decode(base64)));
    }
}
