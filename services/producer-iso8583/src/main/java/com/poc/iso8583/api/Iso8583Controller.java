package com.poc.iso8583.api;

import com.poc.iso8583.service.Iso8583ProducerService;
import com.poc.shared.model.OperationType;
import com.poc.shared.model.PaymentEvent;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/iso8583")
public class Iso8583Controller {

    private final Iso8583ProducerService service;

    public Iso8583Controller(Iso8583ProducerService service) {
        this.service = service;
    }

    @PostMapping("/produce")
    public PaymentEvent produce(@RequestParam(name = "operationType", defaultValue = "AUTHORIZATION") OperationType operationType) {
        return service.sendSample(operationType);
    }
}
