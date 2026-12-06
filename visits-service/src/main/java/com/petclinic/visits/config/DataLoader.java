package com.petclinic.visits.config;

import com.petclinic.visits.model.Visit;
import com.petclinic.visits.repository.VisitRepository;
import org.springframework.boot.CommandLineRunner;
import org.springframework.stereotype.Component;

import java.time.LocalDate;

@Component
public class DataLoader implements CommandLineRunner {

    private final VisitRepository visitRepository;

    public DataLoader(VisitRepository visitRepository) {
        this.visitRepository = visitRepository;
    }

    @Override
    public void run(String... args) throws Exception {
        if (visitRepository.count() > 0) {
            System.out.println("Visits Service: Existing data found, skipping seed.");
            return;
        }
        visitRepository.save(new Visit(1L, "Leo", LocalDate.of(2023, 1, 5), "Rabies vaccination"));
        visitRepository.save(new Visit(1L, "Leo", LocalDate.of(2023, 6, 20), "Annual checkup"));
        visitRepository.save(new Visit(2L, "Basil", LocalDate.of(2023, 3, 15), "Dental cleaning"));
        visitRepository.save(new Visit(3L, "Jewel", LocalDate.of(2023, 8, 10), "Leg injury follow-up"));
        visitRepository.save(new Visit(4L, "Iggy", LocalDate.of(2023, 11, 2), "Routine checkup"));

        System.out.println("✅ Visits Service: Sample data loaded!");
    }
}
