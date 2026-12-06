package com.petclinic.vets.controller;

import com.petclinic.vets.model.Vet;
import com.petclinic.vets.repository.VetRepository;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/vets")
@CrossOrigin(origins = "*")
public class VetController {

    private final VetRepository vetRepository;

    public VetController(VetRepository vetRepository) {
        this.vetRepository = vetRepository;
    }

    @GetMapping
    public List<Vet> getAllVets(@RequestParam(required = false) String specialty) {
        if (specialty != null && !specialty.isEmpty()) {
            return vetRepository.findBySpecialtiesContaining(specialty);
        }
        return vetRepository.findAll();
    }

    @GetMapping("/{id}")
    public ResponseEntity<Vet> getVetById(@PathVariable Long id) {
        return vetRepository.findById(id)
                .map(ResponseEntity::ok)
                .orElse(ResponseEntity.notFound().build());
    }

    @PostMapping
    public Vet createVet(@RequestBody Vet vet) {
        return vetRepository.save(vet);
    }

    @PutMapping("/{id}")
    public ResponseEntity<Vet> updateVet(@PathVariable Long id, @RequestBody Vet vetDetails) {
        return vetRepository.findById(id).map(vet -> {
            vet.setFirstName(vetDetails.getFirstName());
            vet.setLastName(vetDetails.getLastName());
            vet.setSpecialties(vetDetails.getSpecialties());
            return ResponseEntity.ok(vetRepository.save(vet));
        }).orElse(ResponseEntity.notFound().build());
    }
}
