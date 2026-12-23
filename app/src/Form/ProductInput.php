<?php

declare(strict_types=1);

namespace App\Form;

use App\Entity\Product;
use Symfony\Bridge\Doctrine\Validator\Constraints\UniqueEntity;
use Symfony\Component\Validator\Constraints as Assert;

/**
 * Données saisies dans le formulaire. Tant qu'elles ne sont pas validées,
 * elles restent ici : l'entité Product, elle, est toujours complète.
 */
#[UniqueEntity(fields: ['reference'], entityClass: Product::class, message: 'Cette référence existe déjà.')]
final class ProductInput
{
    #[Assert\NotBlank]
    #[Assert\Length(max: 50)]
    #[Assert\Regex(pattern: '/^[A-Za-z0-9._-]+$/', message: 'Lettres, chiffres, points, tirets et soulignés uniquement.')]
    public ?string $reference = null;

    #[Assert\NotBlank]
    #[Assert\Length(max: 150)]
    public ?string $name = null;

    #[Assert\NotBlank]
    #[Assert\Length(max: 100)]
    public ?string $category = null;

    #[Assert\NotBlank]
    #[Assert\PositiveOrZero]
    #[Assert\LessThan(100_000_000)]
    public ?string $price = null;

    #[Assert\Positive]
    #[Assert\LessThan(10_000_000)]
    public ?string $weightInKg = null;

    #[Assert\Length(max: 5000)]
    public ?string $description = null;

    public function toProduct(string $createdBy, \DateTimeImmutable $createdAt): Product
    {
        return new Product(
            reference: (string) $this->reference,
            name: (string) $this->name,
            category: (string) $this->category,
            price: (string) $this->price,
            weightInKg: $this->weightInKg,
            description: $this->description,
            createdBy: $createdBy,
            createdAt: $createdAt,
        );
    }
}
