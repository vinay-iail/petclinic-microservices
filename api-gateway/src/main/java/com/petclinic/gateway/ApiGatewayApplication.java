package com.petclinic.gateway;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;

@SpringBootApplication
public class ApiGatewayApplication {
    public static void main(String[] args) {
        SpringApplication.run(ApiGatewayApplication.class, args);
    }

    @EventListener(ApplicationReadyEvent.class)
    public void printDemoLinks() {
        System.out.println("\n" +
                "============================================================\n" +
                "  PetClinic Microservices - API Gateway Ready (Port 8080)\n" +
                "============================================================\n" +
                "  Web Dashboard : http://localhost:8080\n" +
                "  Frontend Port : http://localhost:3000\n" +
                "------------------------------------------------------------\n" +
                "  REST APIs:\n" +
                "    Owners & Pets : http://localhost:8080/owners\n" +
                "    Veterinarians : http://localhost:8080/vets\n" +
                "    Visits        : http://localhost:8080/visits\n" +
                "    Circuit Test  : http://localhost:8080/visits/pet/1/info\n" +
                "    Breaker State : http://localhost:8083/actuator/health\n" +
                "------------------------------------------------------------\n" +
                "  Circuit Breaker Demo:\n" +
                "    Stop owners : docker compose stop owners-service\n" +
                "    Start owners: docker compose start owners-service\n" +
                "============================================================\n");
    }
}
