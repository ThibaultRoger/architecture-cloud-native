<?php

declare(strict_types=1);

namespace App\Tests;

use Doctrine\DBAL\Connection;
use Symfony\Bundle\FrameworkBundle\KernelBrowser;
use Symfony\Bundle\FrameworkBundle\Test\WebTestCase;
use Symfony\Component\Security\Core\User\OidcUser;

/**
 * Le parcours d'un utilisateur, avec une vraie base MySQL derrière. La page de
 * connexion n'est pas testée ici : elle appartient à Keycloak.
 */
final class ProductTest extends WebTestCase
{
    private KernelBrowser $client;

    protected function setUp(): void
    {
        $this->client = self::createClient(server: ['HTTPS' => 'on']);
        // Chaque test part d'un catalogue vide.
        self::getContainer()->get(Connection::class)->executeStatement('DELETE FROM product');
    }

    public function testUnVisiteurEstRenvoyeVersKeycloak(): void
    {
        $this->client->request('GET', '/');

        self::assertResponseRedirects();
        $adresse = (string) $this->client->getResponse()->headers->get('Location');
        self::assertStringStartsWith('https://auth.produits.test/realms/produits/protocol/openid-connect/auth?', $adresse);

        parse_str((string) parse_url($adresse, \PHP_URL_QUERY), $parametres);
        self::assertSame('produits-web', $parametres['client_id']);
        self::assertSame('https://localhost/oidc/callback', $parametres['redirect_uri']);
        self::assertSame('S256', $parametres['code_challenge_method']);
    }

    public function testUnRetourDeKeycloakFalsifieEstRefuse(): void
    {
        $this->client->followRedirects();
        $this->client->request('GET', '/oidc/callback?code=invente&state=invente');

        self::assertResponseStatusCodeSame(401);
        self::assertSelectorTextContains('h1', 'Connexion impossible');
    }

    public function testLaDeconnexionFermeAussiLaSessionKeycloak(): void
    {
        $this->connecte();
        $this->client->followRedirects(false);
        $this->client->request('GET', '/deconnexion');

        self::assertStringStartsWith(
            'https://auth.produits.test/realms/produits/protocol/openid-connect/logout?',
            (string) $this->client->getResponse()->headers->get('Location'),
        );
    }

    public function testUnProduitAjouteApparaitDansLaListe(): void
    {
        $this->connecte();
        $this->ajoute('REF-1', 'Tournevis');

        self::assertSelectorTextContains('.flash', 'Tournevis');
        self::assertSelectorTextContains('tbody', 'REF-1');
        self::assertSelectorTextContains('tbody', '12,50 €');
        self::assertSelectorTextContains('tbody', 'par alice');
    }

    public function testUneReferenceEnDoubleEstRefusee(): void
    {
        $this->connecte();
        $this->ajoute('REF-1', 'Tournevis');
        $this->ajoute('REF-1', 'Marteau');

        self::assertResponseStatusCodeSame(422);
        self::assertSelectorTextContains('form', 'Cette référence existe déjà.');
    }

    private function connecte(): void
    {
        $this->client->followRedirects();
        // Ce que la session contient après une vraie connexion.
        $this->client->loginUser(
            new OidcUser('alice', sub: 'identifiant-keycloak'),
            tokenAttributes: ['oidc_id_token' => 'jeton-de-test'],
        );
    }

    private function ajoute(string $reference, string $nom): void
    {
        $this->client->request('GET', '/produits/nouveau');
        $this->client->submitForm('Enregistrer', [
            'product[reference]' => $reference,
            'product[name]' => $nom,
            'product[category]' => 'Outils',
            'product[price]' => '12.50',
        ]);
    }
}
