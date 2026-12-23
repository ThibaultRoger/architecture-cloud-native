<?php

declare(strict_types=1);

namespace App\Tests;

use Doctrine\DBAL\Connection;
use Symfony\Bundle\FrameworkBundle\KernelBrowser;
use Symfony\Bundle\FrameworkBundle\Test\WebTestCase;

/**
 * Le parcours d'un utilisateur, avec une vraie base MySQL derrière.
 */
final class ProductTest extends WebTestCase
{
    private KernelBrowser $client;

    protected function setUp(): void
    {
        $this->client = self::createClient();
        // Chaque test part d'un catalogue vide.
        self::getContainer()->get(Connection::class)->executeStatement('DELETE FROM product');
    }

    public function testUnVisiteurEstRenvoyeVersLaConnexion(): void
    {
        $this->client->request('GET', '/');

        self::assertResponseRedirects('/connexion');
    }

    public function testUnMauvaisMotDePasseEstRefuse(): void
    {
        $this->connecte('alice', 'pas-le-bon');

        self::assertSelectorExists('.error');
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

    private function connecte(string $identifiant = 'alice', string $motDePasse = 'mot-de-passe-de-test'): void
    {
        $this->client->followRedirects();
        $this->client->request('GET', '/connexion');
        $this->client->submitForm('Se connecter', [
            '_username' => $identifiant,
            '_password' => $motDePasse,
        ]);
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
