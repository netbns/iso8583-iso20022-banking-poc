package com.poc.iso20022.service;

import com.poc.shared.model.ChannelType;
import com.poc.shared.model.CustomerContext;
import com.poc.shared.model.Iso20022Payload;
import com.poc.shared.model.OperationType;
import com.poc.shared.model.PaymentEvent;
import com.poc.shared.model.SecurityContext;
import com.poc.shared.model.TraceContext;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;
import org.springframework.stereotype.Component;

@Component
public class Iso20022EventFactory {

    public PaymentEvent buildSample(OperationType operationType) {
        String txnId = "TXN-20022-" + System.currentTimeMillis();
        String correlationId = "CORR-20022-" + UUID.randomUUID();
        String endToEndId = "E2E-" + UUID.randomUUID();
        return new PaymentEvent(
                "1.0",
                UUID.randomUUID().toString(),
                txnId,
                ChannelType.ISO20022,
                operationType,
                Instant.now(),
                "producer-iso20022",
                correlationId,
                ChannelType.ISO20022 + "|" + txnId + "|" + operationType,
                new CustomerContext("CUST-2001", "MRC-2040", null, "MX", "MXN"),
                new SecurityContext("SHA-256+PEPPER", null, null),
                new TraceContext(UUID.randomUUID().toString().replace("-", ""), UUID.randomUUID().toString().substring(0, 16)),
                null,
                new Iso20022Payload(
                        "pacs.008",
                        "INS-300045",
                        endToEndId,
                        "MX12BANK000000001",
                        "MX12BANK000000778",
                        BigDecimal.valueOf(1250.75),
                        "SLEV",
                        "Invoice 88912",
                        "GDDS"
                )
        );
    }
}
