package com.poc.consumer.service;

import com.poc.consumer.domain.AccountEntity;
import com.poc.consumer.domain.AccountType;
import com.poc.consumer.repository.AccountRepository;
import com.poc.shared.model.OperationType;
import com.poc.shared.model.PaymentEvent;
import java.math.BigDecimal;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

@Service
public class OperationEngineService {

    private final AccountRepository accountRepository;
    private final BigDecimal defaultAccountBalance;
    private final BigDecimal premiumOverdraftLimit;

    public OperationEngineService(
            AccountRepository accountRepository,
            @Value("${app.accounts.default-balance:10000.00}") BigDecimal defaultAccountBalance,
            @Value("${app.accounts.premium-overdraft-limit:5000.00}") BigDecimal premiumOverdraftLimit
    ) {
        this.accountRepository = accountRepository;
        this.defaultAccountBalance = defaultAccountBalance;
        this.premiumOverdraftLimit = premiumOverdraftLimit;
    }

    public OperationResult apply(PaymentEvent event, BigDecimal amount) {
        String source = resolveSourceAccount(event);
        String destination = resolveDestinationAccount(event);

        return switch (event.operationType()) {
            case AUTHORIZATION, HOLD, CAPTURE, DEBIT -> {
                AccountEntity sourceAccount = getOrCreate(source);
                debit(sourceAccount, amount);
                accountRepository.save(sourceAccount);
                yield new OperationResult(source, null);
            }
            case CREDIT, REFUND -> {
                AccountEntity destinationAccount = getOrCreate(destination);
                credit(destinationAccount, amount);
                accountRepository.save(destinationAccount);
                yield new OperationResult(null, destination);
            }
            case REVERSAL -> {
                AccountEntity sourceAccount = getOrCreate(source);
                credit(sourceAccount, amount);
                accountRepository.save(sourceAccount);
                yield new OperationResult(source, null);
            }
            case CREDIT_TRANSFER -> {
                AccountEntity sourceAccount = getOrCreate(source);
                AccountEntity destinationAccount = getOrCreate(destination);
                debit(sourceAccount, amount);
                credit(destinationAccount, amount);
                accountRepository.save(sourceAccount);
                accountRepository.save(destinationAccount);
                yield new OperationResult(source, destination);
            }
        };
    }

    private AccountEntity getOrCreate(String accountNumber) {
        return accountRepository.findByAccountNumber(accountNumber)
                .orElseGet(() -> {
                    AccountEntity account = new AccountEntity();
                    account.setAccountNumber(accountNumber);
                    account.setAccountType(resolveAccountType(accountNumber));
                    account.setBalance(defaultAccountBalance);
                    account.setOverdraftLimit(account.getAccountType() == AccountType.PREMIUM ? premiumOverdraftLimit : BigDecimal.ZERO);
                    return accountRepository.save(account);
                });
    }

    private AccountType resolveAccountType(String accountNumber) {
        return accountNumber != null && accountNumber.startsWith("PREM-") ? AccountType.PREMIUM : AccountType.STANDARD;
    }

    private void debit(AccountEntity account, BigDecimal amount) {
        BigDecimal newBalance = account.getBalance().subtract(amount);
        BigDecimal minAllowedBalance = account.getAccountType() == AccountType.PREMIUM
                ? account.getOverdraftLimit().negate()
                : BigDecimal.ZERO;
        if (newBalance.compareTo(minAllowedBalance) < 0) {
            throw new IllegalStateException("Insufficient funds for account " + account.getAccountNumber());
        }
        account.setBalance(newBalance);
    }

    private void credit(AccountEntity account, BigDecimal amount) {
        account.setBalance(account.getBalance().add(amount));
    }

    private String resolveSourceAccount(PaymentEvent event) {
        if (event.iso20022Payload() != null && event.iso20022Payload().debtorAccount() != null) {
            return event.iso20022Payload().debtorAccount();
        }
        if (event.securityContext() != null && event.securityContext().panToken() != null) {
            return "CARD-" + event.securityContext().panToken();
        }
        return "CARD-UNKNOWN";
    }

    private String resolveDestinationAccount(PaymentEvent event) {
        if (event.iso20022Payload() != null && event.iso20022Payload().creditorAccount() != null) {
            return event.iso20022Payload().creditorAccount();
        }
        if (event.customerContext() != null && event.customerContext().merchantId() != null) {
            return "MRC-" + event.customerContext().merchantId();
        }
        return "MRC-DEFAULT";
    }

    public record OperationResult(String sourceAccount, String destinationAccount) {
    }
}
