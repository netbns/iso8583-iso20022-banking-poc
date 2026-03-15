package com.poc.iso20022.service;

import com.poc.shared.model.OperationType;
import com.poc.shared.model.PaymentEvent;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.stereotype.Service;

@Service
public class Iso20022ProducerService {

    private final KafkaTemplate<String, PaymentEvent> kafkaTemplate;
    private final Iso20022EventFactory factory;
    private final String topic;

    public Iso20022ProducerService(
            KafkaTemplate<String, PaymentEvent> kafkaTemplate,
            Iso20022EventFactory factory,
            @Value("${app.kafka.topic}") String topic
    ) {
        this.kafkaTemplate = kafkaTemplate;
        this.factory = factory;
        this.topic = topic;
    }

    public PaymentEvent sendSample(OperationType operationType) {
        PaymentEvent event = factory.buildSample(operationType);
        String key = event.iso20022Payload() != null ? event.iso20022Payload().endToEndId() : event.transactionId();
        kafkaTemplate.send(topic, key, event);
        return event;
    }
}
