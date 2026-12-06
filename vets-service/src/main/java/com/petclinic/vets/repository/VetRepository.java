package com.petclinic.vets.repository;

import com.petclinic.vets.model.Vet;
import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface VetRepository extends JpaRepository<Vet, Long> {
    List<Vet> findBySpecialtiesContaining(String specialty);
}
