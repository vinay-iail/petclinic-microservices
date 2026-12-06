package com.petclinic.visits.controller;

import com.petclinic.visits.client.OwnersClient;
import com.petclinic.visits.model.Visit;
import com.petclinic.visits.repository.VisitRepository;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/visits")
@CrossOrigin(origins = "*")
public class VisitController {

    private final VisitRepository visitRepository;
    private final OwnersClient ownersClient;

    public VisitController(VisitRepository visitRepository, OwnersClient ownersClient) {
        this.visitRepository = visitRepository;
        this.ownersClient = ownersClient;
    }

    @GetMapping
    public List<Visit> getAllVisits() {
        return visitRepository.findAll();
    }

    @GetMapping("/{id}")
    public ResponseEntity<Visit> getVisitById(@PathVariable Long id) {
        return visitRepository.findById(id)
                .map(ResponseEntity::ok)
                .orElse(ResponseEntity.notFound().build());
    }

    @GetMapping("/pet/{petId}")
    public List<Visit> getVisitsByPet(@PathVariable Long petId) {
        return visitRepository.findByPetId(petId);
    }

    @PostMapping
    public ResponseEntity<?> createVisit(@RequestBody Visit visit) {
        // Calls Owners Service via circuit-breaker-protected client
        Map<String, Object> petInfo = ownersClient.getPetById(visit.getPetId());

        if (petInfo != null && petInfo.containsKey("name")) {
            visit.setPetName((String) petInfo.get("name"));
        } else {
            visit.setPetName("Unknown Pet");
        }

        if (visit.getVisitDate() == null) {
            visit.setVisitDate(LocalDate.now());
        }

        Visit saved = visitRepository.save(visit);

        // Return visit + pet info (may be fallback)
        Map<String, Object> response = new java.util.HashMap<>();
        response.put("visit", saved);
        response.put("petInfo", petInfo);
        boolean isFallback = petInfo != null && Boolean.TRUE.equals(petInfo.get("_fallback"));
        response.put("circuitBreakerStatus", isFallback ? "OPEN (fallback used)" : "CLOSED (healthy)");
        return ResponseEntity.ok(response);
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<Void> deleteVisit(@PathVariable Long id) {
        return visitRepository.findById(id).map(visit -> {
            visitRepository.delete(visit);
            return ResponseEntity.ok().<Void>build();
        }).orElse(ResponseEntity.notFound().build());
    }

    @GetMapping("/pet/{petId}/info")
    public ResponseEntity<Map<String, Object>> getPetInfo(@PathVariable Long petId) {
        Map<String, Object> petInfo = ownersClient.getPetById(petId);
        return ResponseEntity.ok(petInfo);
    }
}
