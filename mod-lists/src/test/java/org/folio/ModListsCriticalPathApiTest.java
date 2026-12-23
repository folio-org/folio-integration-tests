package org.folio;

import org.folio.test.TestBaseEureka;
import org.folio.test.annotation.FolioTest;
import org.folio.test.config.TestModuleConfiguration;
import org.folio.test.services.TestIntegrationService;
import org.folio.test.services.TestRailService;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import static org.folio.test.config.TestParam.TEST_TENANT;
import static org.folio.test.config.TestParam.TEST_TENANT_ID;

@FolioTest(team = "athena", module = "mod-lists")
public class ModListsCriticalPathApiTest extends TestBaseEureka {
    private static final String TEST_BASE_PATH =
            "classpath:athena/mod-lists/features/";

    public ModListsCriticalPathApiTest() {
        super(
                new TestIntegrationService(new TestModuleConfiguration(TEST_BASE_PATH)),
                new TestRailService()
        );
    }

    @BeforeAll
    public void setup() {
        runFeature("classpath:athena/mod-lists/lists-critical-path-junit.feature");
    }

    @AfterAll
    public void tearDown() {
        try {
            runFeature("classpath:common/eureka/destroy-data.feature");
        } finally {
            System.clearProperty(TEST_TENANT.getValue());
            System.clearProperty(TEST_TENANT_ID.getValue());
        }
    }

    @Test
    @DisplayName("(C1348599) Agreements + Lines ET Displays Agreement And Line Records")
    void testAgreementLinesEntityType() {
        runFeatureTest("agreement-lines-entity-type");
    }

    @Test
    @DisplayName("(C1373047) Agreements - Invoices - Orders ET Displays Agreement, Lines, PO Lines And Invoice Lines")
    void testAgreementsInvoicesOrdersEntityType() {
        runFeatureTest("agreements-invoices-orders-entity-type");
    }
}
