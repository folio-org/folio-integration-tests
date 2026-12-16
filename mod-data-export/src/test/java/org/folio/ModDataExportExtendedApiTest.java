package org.folio;


import static org.folio.test.config.TestParam.TEST_TENANT;
import static org.folio.test.config.TestParam.TEST_TENANT_ID;

import org.folio.test.TestBaseEureka;
import org.folio.test.annotation.FolioTest;
import org.folio.test.config.TestModuleConfiguration;
import org.folio.test.services.TestIntegrationService;
import org.folio.test.services.TestRailService;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.MethodOrderer;
import org.junit.jupiter.api.Order;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.TestMethodOrder;

@FolioTest(team = "athena", module = "data-export")
@TestMethodOrder(MethodOrderer.OrderAnnotation.class)
public class ModDataExportExtendedApiTest extends TestBaseEureka {
    private static final String TEST_BASE_PATH = "classpath:athena/dataexport/features/";

    public ModDataExportExtendedApiTest() {
        super(new TestIntegrationService(
                new TestModuleConfiguration(TEST_BASE_PATH)), new TestRailService());
    }

    @BeforeAll
    public void modDataExportTestsBeforeAll() {
        runFeature("classpath:athena/dataexport/data-export-basic-junit.feature");
    }

    @AfterAll
    public void modDataExportTestsAfterAll() {
        try {
            runFeature("classpath:common/eureka/destroy-data.feature");
        } finally {
            // Do not reuse this tenant name/id in the next test class of the same JVM
            System.clearProperty(TEST_TENANT.getValue());
            System.clearProperty(TEST_TENANT_ID.getValue());
        }
    }

    @Test
    void testExportC15847() {
        runFeatureTest("export-for-cql-C15847.feature");
    }

    @Test
    void testExportC350511() {
        runFeatureTest("export-for-holdings-default-mapping-C350511.feature");
    }

    @Test
    void testExportC350518() {
        runFeatureTest("export-for-holdings-C350518.feature");
    }
}
