package com.petclinic.owners.config;

import com.petclinic.owners.model.Owner;
import com.petclinic.owners.model.Pet;
import com.petclinic.owners.repository.OwnerRepository;
import com.petclinic.owners.repository.PetRepository;
import org.springframework.boot.CommandLineRunner;
import org.springframework.stereotype.Component;

@Component
public class DataLoader implements CommandLineRunner {

    private final OwnerRepository ownerRepository;
    private final PetRepository petRepository;

    public DataLoader(OwnerRepository ownerRepository, PetRepository petRepository) {
        this.ownerRepository = ownerRepository;
        this.petRepository = petRepository;
    }

    @Override
    public void run(String... args) throws Exception {
        if (ownerRepository.count() > 0) {
            System.out.println("Owners & Pets Service: Existing data found, skipping seed.");
            return;
        }
        Owner george = ownerRepository.save(new Owner("George", "Franklin", "110 W. Liberty St.", "Madison", "6085551023"));
        Owner betty = ownerRepository.save(new Owner("Betty", "Davis", "638 Cardinal Ave.", "Sun Prairie", "6085551749"));
        Owner harold = ownerRepository.save(new Owner("Harold", "Davis", "563 Friendly St.", "Windsor", "6085558763"));
        Owner peter = ownerRepository.save(new Owner("Peter", "McTavish", "2387 S. Fair Way", "Madison", "6085552765"));
        Owner jean = ownerRepository.save(new Owner("Jean", "Coleman", "105 N. Lake St.", "Monona", "6085552654"));

        petRepository.save(new Pet("Leo", "2010-09-07", "cat", george));
        petRepository.save(new Pet("Basil", "2012-08-06", "hamster", betty));
        petRepository.save(new Pet("Jewel", "2010-03-07", "dog", harold));
        petRepository.save(new Pet("Iggy", "2010-11-30", "lizard", peter));
        petRepository.save(new Pet("George", "2010-01-20", "snake", jean));
        petRepository.save(new Pet("Mulligan", "2007-02-24", "dog", jean));

        System.out.println("✅ Owners & Pets Service: Sample data loaded!");
    }
}
