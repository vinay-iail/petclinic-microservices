package com.petclinic.vets.config;

import com.petclinic.vets.model.Vet;
import com.petclinic.vets.repository.VetRepository;
import org.springframework.boot.CommandLineRunner;
import org.springframework.stereotype.Component;

import java.util.List;

@Component
public class DataLoader implements CommandLineRunner {

    private final VetRepository vetRepository;

    public DataLoader(VetRepository vetRepository) {
        this.vetRepository = vetRepository;
    }

    @Override
    public void run(String... args) throws Exception {
        if (vetRepository.count() > 0) {
            System.out.println("Vets Service: Existing data found, skipping seed.");
            return;
        }
        vetRepository.save(new Vet("James", "Carter", List.of()));
        vetRepository.save(new Vet("Helen", "Leary", List.of("radiology")));
        vetRepository.save(new Vet("Linda", "Douglas", List.of("dentistry", "surgery")));
        vetRepository.save(new Vet("Rafael", "Ortega", List.of("surgery")));
        vetRepository.save(new Vet("Henry", "Stevens", List.of("radiology")));
        vetRepository.save(new Vet("Sharon", "Jenkins", List.of()));

        System.out.println("✅ Vets Service: Sample data loaded!");
    }
}
