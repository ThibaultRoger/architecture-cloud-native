<?php

declare(strict_types=1);

namespace App\Controller;

use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Security\Http\Authentication\AuthenticationUtils;

/**
 * Plus de formulaire ici : Keycloak demande le mot de passe, l'appli ne le voit
 * jamais. Il ne reste qu'une page pour les connexions qui échouent.
 */
final class SecurityController extends AbstractController
{
    #[Route('/connexion-impossible', name: 'login_failed', methods: ['GET'])]
    public function failed(AuthenticationUtils $authentication): Response
    {
        return $this->render('security/failed.html.twig', [
            'error' => $authentication->getLastAuthenticationError(),
        ], new Response(status: Response::HTTP_UNAUTHORIZED));
    }
}
