package com.poc.consumer.service;

import com.poc.consumer.domain.IdempotencyKeyEntity;
import com.poc.consumer.domain.TransactionEntity;
import com.poc.consumer.repository.IdempotencyKeyRepository;
import com.poc.consumer.repository.TransactionRepository;
import com.poc.shared.model.PaymentEvent;
import java.math.BigDecimal;
import java.time.Instant;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.kafka.annotation.KafkaListener;
import org.springframework.kafka.support.Acknowledgment;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class PaymentConsumerService {

    private static final Logger LOGGER = LoggerFactory.getLogger(PaymentConsumerService.class);

    private final TransactionRepository transactionRepository;
    private final IdempotencyKeyRepository idempotencyKeyRepository;
    private final OperationEngineService operationEngineService;
    private final DlqPublisherService dlqPublisherService;

    public PaymentConsumerService(
            TransactionRepository transactionRepository,
            IdempotencyKeyRepository idempotencyKeyRepository,
            OperationEngineService operationEngineService,
            DlqPublisherService dlqPublisherService
    ) {
        this.transactionRepository = transactionRepository;
        this.idempotencyKeyRepository = idempotencyKeyRepository;
        this.operationEngineService = operationEngineService;
        this.dlqPublisherService = dlqPublisherService;
    }

    @KafkaListener(topics = "${app.kafka.topics.iso8583}", groupId = "${spring.kafka.consumer.group-id}")
    @Transactional
    public void consumeIso8583(PaymentEvent event, Acknowledgment acknowledgment) {
        process(event, acknowledgment);
    }

    @KafkaListener(topics = "${app.kafka.topics.iso20022}", groupId = "${spring.kafka.consumer.group-id}")
    @Transactional
    public void consumeIso20022(PaymentEvent event, Acknowledgment acknowledgment) {
        process(event, acknowledgment);
    }

    private void process(PaymentEvent event, Acknowledgment acknowledgment) {
        if (idempotencyKeyRepository.findByIdempotencyKey(event.idempotencyKey()).isPresent()) {
            LOGGER.info("Skipping duplicate event idempotencyKey={}", event.idempotencyKey());
            acknowledgment.acknowledge();
            return;
        }

        BigDecimal amount = resolveAmount(event);
        TransactionEntity entity = buildBaseTransaction(event, amount);
        try {
            OperationEngineService.OperationResult operationResult = operationEngineService.apply(event, amount);
            entity.setSourceAccount(operationResult.sourceAccount());
            entity.setDestinationAccount(operationResult.destinationAccount());
            entity.setStatus("PROCESSED");

            IdempotencyKeyEntity keyEntity = new IdempotencyKeyEntity();
            keyEntity.setIdempotencyKey(event.idempotencyKey());
            keyEntity.setCreatedAt(Instant.now());

            transactionRepository.save(entity);
            idempotencyKeyRepository.save(keyEntity);
            acknowledgment.acknowledge();
            LOGGER.info(
                    "Processed transactionId={} channel={} operation={} amount={}",
                    event.transactionId(), event.channel(), event.operationType(), amount
            );
        } catch (Exception exception) {
            entity.setStatus("FAILED");
            entity.setFailureReason(exception.getMessage());
            transactionRepository.save(entity);
            dlqPublisherService.publish(event, exception);
            acknowledgment.acknowledge();
            LOGGER.warn(
                    "Failed transactionId={} operation={} reason={}",
                    event.transactionId(), event.operationType(), exception.getMessage()
            );
        }
    }

    private TransactionEntity buildBaseTransaction(PaymentEvent event, BigDecimal amount) {
        TransactionEntity entity = new TransactionEntity();
        entity.setIdempotencyKey(event.idempotencyKey());
        entity.setTransactionId(event.transactionId());
        entity.setChannel(event.channel());
        entity.setOperationType(event.operationType());
        entity.setAmount(amount);
        entity.setProcessedAt(Instant.now());
        return entity;
    }

    private BigDecimal resolveAmount(PaymentEvent event) {
        if (event.iso8583Payload() != null) {
            return event.iso8583Payload().amount();
        }
        if (event.iso20022Payload() != null) {
            return event.iso20022Payload().interbankSettlementAmount();
        }
        return BigDecimal.ZERO;
    }
}
