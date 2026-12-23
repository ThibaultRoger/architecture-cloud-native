<?php

declare(strict_types=1);

namespace App\Entity;

use App\Repository\ProductRepository;
use Doctrine\DBAL\Types\Types;
use Doctrine\ORM\Mapping as ORM;

#[ORM\Entity(repositoryClass: ProductRepository::class)]
#[ORM\Table(name: 'product')]
class Product
{
    #[ORM\Id]
    #[ORM\GeneratedValue]
    #[ORM\Column]
    private ?int $id = null;

    public function __construct(
        #[ORM\Column(length: 50, unique: true)]
        private(set) string $reference,
        #[ORM\Column(length: 150)]
        private(set) string $name,
        #[ORM\Column(length: 100)]
        private(set) string $category,
        #[ORM\Column(type: Types::DECIMAL, precision: 10, scale: 2)]
        private(set) string $price,
        #[ORM\Column(type: Types::DECIMAL, precision: 10, scale: 3, nullable: true)]
        private(set) ?string $weightInKg,
        #[ORM\Column(type: Types::TEXT, nullable: true)]
        private(set) ?string $description,
        // Simple texte, sans clé étrangère : à l'étape 3, l'utilisateur vivra
        // dans Keycloak et non dans cette base.
        #[ORM\Column(length: 180)]
        private(set) string $createdBy,
        #[ORM\Column]
        private(set) \DateTimeImmutable $createdAt,
    ) {
    }

    public function getId(): ?int
    {
        return $this->id;
    }
}
