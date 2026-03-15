package com.poc.iso8583.service;

import com.poc.shared.model.ChannelType;
import com.poc.shared.model.CustomerContext;
import com.poc.shared.model.Iso8583Payload;
import com.poc.shared.model.OperationType;
import com.poc.shared.model.PaymentEvent;
import com.poc.shared.model.SecurityContext;
import com.poc.shared.model.TraceContext;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;
import org.springframework.stereotype.Component;

@Component
public class Iso8583EventFactory {

    public PaymentEvent buildSample(OperationType operationType) {
        String txnId = "TXN-8583-" + System.currentTimeMillis();
        String correlationId = "CORR-8583-" + UUID.randomUUID();
        return new PaymentEvent(
                "1.0",
                UUID.randomUUID().toString(),
                txnId,
                ChannelType.ISO8583,
                operationType,
                Instant.now(),
                "producer-iso8583",
                correlationId,
                ChannelType.ISO8583 + "|" + txnId + "|" + operationType,
                new CustomerContext("CUST-1001", "MRC-2040", "TERM-7788", "MX", "MXN"),
                new SecurityContext("SHA-256+PEPPER", "tok_8583_" + UUID.randomUUID(), "4242"),
                new TraceContext(UUID.randomUUID().toString().replace("-", ""), UUID.randomUUID().toString().substring(0, 16)),
                new Iso8583Payload(
                        "0200",
                        "000000",
                        "123456",
                        "987654321012",
                        BigDecimal.valueOf(1250.75),
                        "5411",
                        "051",
                        "8000048000",
                        "80",
                        "06010A03A40000"
                ),
                null
        );
    }
}
