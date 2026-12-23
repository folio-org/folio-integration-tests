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
public class ModFqmManagerTest extends TestBaseEureka {

    private static final String TEST_BASE_PATH = "classpath:athena/mod-fqm-manager/features/";

    public ModFqmManagerTest() {
        super(new TestIntegrationService(new TestModuleConfiguration(TEST_BASE_PATH)));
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

    static List<Arguments> features() {
        return Stream
                .of(
                        "entity-types",
                        "validate-entity-type",
                        "custom-entity-types",
                        "migration",
                        "query/basic-usage",
                        "query/operators-basic",
                        "query/operators-array",
                        "query/per-entity-type",
                        "query/marc-fields",
                        "query/marc-byte-positions-srs",
                        "query/marc-byte-positions-instance",
                        "query/marc-byte-positions-authority",
                        "query/special-field-tests",
                        "query/validation",
                        "consortia/consortia-fqm",
                        "query/request-entity-type",
                        "query/request-entity-permissions",
                        "query/request-item-reconciliation",
                        "query/request-collection-analysis"
                )
                .map(Arguments::of)
                .toList();
    }

    @ParameterizedTest
    @MethodSource("features")
    void featureTest(String feature) {
        runFeatureTest(feature);
    }
}
