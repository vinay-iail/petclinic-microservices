package com.petclinic.visits.model;

import jakarta.persistence.*;
import java.time.LocalDate;

@Entity
@Table(name = "visits")
public class Visit {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    private Long petId;
    private String petName;
    private LocalDate visitDate;
    private String description;

    public Visit() {}

    public Visit(Long petId, String petName, LocalDate visitDate, String description) {
        this.petId = petId;
        this.petName = petName;
        this.visitDate = visitDate;
        this.description = description;
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }
    public Long getPetId() { return petId; }
    public void setPetId(Long petId) { this.petId = petId; }
    public String getPetName() { return petName; }
    public void setPetName(String petName) { this.petName = petName; }
    public LocalDate getVisitDate() { return visitDate; }
    public void setVisitDate(LocalDate visitDate) { this.visitDate = visitDate; }
    public String getDescription() { return description; }
    public void setDescription(String description) { this.description = description; }
}
