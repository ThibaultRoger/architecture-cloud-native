<?php

declare(strict_types=1);

namespace App\Tests;

use Symfony\Component\HttpClient\Response\JsonMockResponse;

/**
 * Remplace Keycloak dans les tests : il répond à la seule question posée avant la
 * connexion, « quelles sont tes adresses ? ».
 */
final class FauxKeycloak
{
    public function __invoke(string $method, string $url): JsonMockResponse
    {
        $public = 'https://auth.produits.test/realms/produits';
        $interne = 'https://keycloak-service.keycloak.svc:8443/realms/produits';

        if ($url !== $interne.'/.well-known/openid-configuration') {
            throw new \LogicException(\sprintf('Appel inattendu à Keycloak : %s %s', $method, $url));
        }

        return new JsonMockResponse([
            'issuer' => $public,
            'authorization_endpoint' => $public.'/protocol/openid-connect/auth',
            'end_session_endpoint' => $public.'/protocol/openid-connect/logout',
            'token_endpoint' => $interne.'/protocol/openid-connect/token',
            'userinfo_endpoint' => $interne.'/protocol/openid-connect/userinfo',
            'jwks_uri' => $interne.'/protocol/openid-connect/certs',
        ]);
    }
}
