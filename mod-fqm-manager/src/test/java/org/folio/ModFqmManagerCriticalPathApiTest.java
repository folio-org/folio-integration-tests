package org.folio;

import org.folio.test.TestBaseEureka;
import org.folio.test.annotation.FolioTest;
import org.folio.test.config.TestModuleConfiguration;
import org.folio.test.services.TestIntegrationService;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.Arguments;
import org.junit.jupiter.params.provider.MethodSource;

import java.util.List;
import java.util.stream.Stream;

import static org.folio.test.config.TestParam.TEST_TENANT;
import static org.folio.test.config.TestParam.TEST_TENANT_ID;

@FolioTest(team = "athena", module = "mod-fqm-manager")
public class ModFqmManagerCriticalPathApiTest extends TestBaseEureka {

    private static final String TEST_BASE_PATH = "classpath:athena/mod-fqm-manager/features/";


    public ModFqmManagerCriticalPathApiTest() {
        super(
                new TestIntegrationService(new TestModuleConfiguration(TEST_BASE_PATH)),
                new TestRailService()
        );
    }

    @BeforeAll
    public void setup() {
        runFeature("classpath:athena/mod-fqm-manager/fqm-junit.feature");
    }

    @AfterAll
    public void tearDown() {
        try {
            runFeature("classpath:athena/mod-fqm-manager/fqm-destroy-data.feature");
        } finally {
            System.clearProperty(TEST_TENANT.getValue());
            System.clearProperty(TEST_TENANT_ID.getValue());
        }
    }

    @Test
    @DisplayName("(C1632081) FQM API: Query and retrieve MARC Leader and control field (006, 007, 008) byte positions in simple_srs_record")
    void testQueryMarcBytePositionsSrs() {
        runFeatureTest("query/marc-byte-positions-srs");
    }

    @Test
    @DisplayName("(C1632083) FQM API: Query and retrieve MARC Leader and control field (006, 007, 008) byte positions in composite_instance_srs_bib")
    void testQueryMarcBytePositionsInstance() {
        runFeatureTest("query/marc-byte-positions-instance");
    }

    @Test
    @DisplayName("(C1632082) FQM API: Query and retrieve MARC authority Leader and 008 byte positions in composite_authority_details")
    void testAgreementsInvoicesOrdersEntityType() {
        runFeatureTest("query/marc-byte-positions-authority");
    }
}
