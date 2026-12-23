<?php

declare(strict_types=1);

namespace App\Controller;

use App\Form\ProductInput;
use App\Form\ProductType;
use App\Repository\ProductRepository;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Security\Core\User\UserInterface;
use Symfony\Component\Security\Http\Attribute\CurrentUser;

final class ProductController extends AbstractController
{
    public function __construct(private readonly ProductRepository $products)
    {
    }

    #[Route('/', name: 'product_index', methods: ['GET'])]
    public function index(): Response
    {
        return $this->render('product/index.html.twig', [
            'products' => $this->products->findMostRecentFirst(),
        ]);
    }

    #[Route('/produits/nouveau', name: 'product_new', methods: ['GET', 'POST'])]
    public function new(Request $request, #[CurrentUser] UserInterface $user): Response
    {
        $input = new ProductInput();
        $form = $this->createForm(ProductType::class, $input);
        $form->handleRequest($request);

        if ($form->isSubmitted() && $form->isValid()) {
            $product = $input->toProduct($user->getUserIdentifier(), new \DateTimeImmutable());
            $this->products->save($product);
            $this->addFlash('success', \sprintf('« %s » est enregistré.', $product->name));

            return $this->redirectToRoute('product_index');
        }

        return $this->render('product/new.html.twig', ['form' => $form]);
    }
}
