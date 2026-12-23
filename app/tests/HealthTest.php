<?php

declare(strict_types=1);

namespace App\Tests;

use Symfony\Bundle\FrameworkBundle\Test\WebTestCase;

/**
 * Les sondes : si elles cassent, Kubernetes ne met plus aucun pod en service.
 */
final class HealthTest extends WebTestCase
{
    public function testLesSondesRepondentSansConnexion(): void
    {
        $client = self::createClient();

        $client->request('GET', '/health/live');
        self::assertResponseIsSuccessful();

        $client->request('GET', '/health/ready');
        self::assertResponseIsSuccessful();
    }
}
