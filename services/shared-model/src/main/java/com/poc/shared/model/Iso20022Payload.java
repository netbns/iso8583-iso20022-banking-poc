package com.poc.shared.model;

import java.math.BigDecimal;

public record Iso20022Payload(
        String messageType,
        String instructionId,
        String endToEndId,
        String debtorAccount,
        String creditorAccount,
        BigDecimal interbankSettlementAmount,
        String chargeBearer,
        String remittanceInformation,
        String purposeCode
) {
}
