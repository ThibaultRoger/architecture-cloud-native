<?php

declare(strict_types=1);

namespace App\Controller;

use Doctrine\DBAL\Connection;
use Psr\Log\LoggerInterface;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Routing\Attribute\Route;

/**
 * Les deux questions que Kubernetes pose à chaque pod.
 */
#[Route('/health', methods: ['GET'])]
final readonly class HealthController
{
    /**
     * « Es-tu vivant ? » Si non, Kubernetes redémarre le conteneur.
     * On ne teste pas la base ici : redémarrer PHP ne répare pas MySQL.
     */
    #[Route('/live', name: 'health_live')]
    public function live(): Response
    {
        return new Response('ok', Response::HTTP_OK, ['Content-Type' => 'text/plain']);
    }

    /**
     * « Peux-tu recevoir du trafic ? » Si non, le pod est retiré du Service,
     * sans être redémarré, jusqu'à ce que la base réponde de nouveau.
     */
    #[Route('/ready', name: 'health_ready')]
    public function ready(Connection $connection, LoggerInterface $logger): Response
    {
        try {
            $connection->executeQuery('SELECT 1');
        } catch (\Throwable $exception) {
            $logger->warning('Base de données injoignable.', ['exception' => $exception]);

            return new Response('base injoignable', Response::HTTP_SERVICE_UNAVAILABLE, ['Content-Type' => 'text/plain']);
        }

        return new Response('ok', Response::HTTP_OK, ['Content-Type' => 'text/plain']);
    }
}
