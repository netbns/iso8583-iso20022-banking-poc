package com.poc.iso20022.api;

import com.poc.iso20022.service.Iso20022ProducerService;
import com.poc.shared.model.OperationType;
import com.poc.shared.model.PaymentEvent;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/iso20022")
public class Iso20022Controller {

    private final Iso20022ProducerService service;

    public Iso20022Controller(Iso20022ProducerService service) {
        this.service = service;
    }

    @PostMapping("/produce")
    public PaymentEvent produce(@RequestParam(name = "operationType", defaultValue = "CREDIT_TRANSFER") OperationType operationType) {
        return service.sendSample(operationType);
    }
}
