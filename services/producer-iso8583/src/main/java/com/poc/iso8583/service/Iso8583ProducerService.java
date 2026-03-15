package com.poc.iso8583.service;

import com.poc.shared.model.OperationType;
import com.poc.shared.model.PaymentEvent;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.stereotype.Service;

@Service
public class Iso8583ProducerService {

    private final KafkaTemplate<String, PaymentEvent> kafkaTemplate;
    private final Iso8583EventFactory factory;
    private final String topic;

    public Iso8583ProducerService(
            KafkaTemplate<String, PaymentEvent> kafkaTemplate,
            Iso8583EventFactory factory,
            @Value("${app.kafka.topic}") String topic
    ) {
        this.kafkaTemplate = kafkaTemplate;
        this.factory = factory;
        this.topic = topic;
    }

    public PaymentEvent sendSample(OperationType operationType) {
        PaymentEvent event = factory.buildSample(operationType);
        kafkaTemplate.send(topic, event.securityContext().panToken(), event);
        return event;
    }
}
