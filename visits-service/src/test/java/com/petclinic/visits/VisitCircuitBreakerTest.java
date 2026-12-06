package com.petclinic.visits;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;

import static org.hamcrest.Matchers.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
@TestPropertySource(properties = {
        "services.owners-url=http://localhost:19999",
        "aws.xray.enabled=false"
})
class VisitCircuitBreakerTest {

    @Autowired
    private MockMvc mockMvc;

    @Test
    void shouldReturnSeededVisits() throws Exception {
        mockMvc.perform(get("/visits"))
                .andExpect(status().isOk())
                .andExpect(header().exists("X-Correlation-Id"))
                .andExpect(jsonPath("$", hasSize(greaterThanOrEqualTo(5))));
    }

    @Test
    void shouldReturnFallbackWhenOwnersServiceIsDown() throws Exception {
        mockMvc.perform(get("/visits/pet/1/info"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$._fallback", is(true)))
                .andExpect(jsonPath("$.name", is("Unknown Pet")));
    }

    @Test
    void shouldCreateVisitGracefullyUsingFallback() throws Exception {
        String body = """
                {
                  "petId": 1,
                  "description": "CI Resilience4j fallback test"
                }
                """;
        mockMvc.perform(post("/visits")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.visit.petName", is("Unknown Pet")))
                .andExpect(jsonPath("$.petInfo._fallback", is(true)));
    }
}
