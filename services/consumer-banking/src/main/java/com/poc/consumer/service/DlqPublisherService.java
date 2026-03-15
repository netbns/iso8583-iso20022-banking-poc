package com.poc.consumer.service;

import com.poc.shared.model.PaymentEvent;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.kafka.core.KafkaTemplate;
import org.springframework.stereotype.Service;

@Service
public class DlqPublisherService {

    private static final Logger LOGGER = LoggerFactory.getLogger(DlqPublisherService.class);

    private final KafkaTemplate<String, PaymentEvent> kafkaTemplate;
    private final String dlqTopic;

    public DlqPublisherService(
            KafkaTemplate<String, PaymentEvent> kafkaTemplate,
            @Value("${app.kafka.topics.dlq:payments.dlq}") String dlqTopic
    ) {
        this.kafkaTemplate = kafkaTemplate;
        this.dlqTopic = dlqTopic;
    }

    public void publish(PaymentEvent event, Exception exception) {
        kafkaTemplate.send(dlqTopic, event.idempotencyKey(), event);
        LOGGER.error("Published event to DLQ topic={} transactionId={} reason={}", dlqTopic, event.transactionId(), exception.getMessage());
    }
}
