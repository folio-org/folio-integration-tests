package org.folio;

import org.folio.test.TestBaseEureka;
import org.folio.test.annotation.FolioTest;
import org.folio.test.config.TestModuleConfiguration;
import org.folio.test.services.TestIntegrationService;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;

import static org.folio.test.config.TestParam.TEST_TENANT;
import static org.folio.test.config.TestParam.TEST_TENANT_ID;

@FolioTest(team = "athena", module = "mod-lists")
public class ModListsTest extends TestBaseEureka {
    private static final String TEST_BASE_PATH =
            "classpath:athena/mod-lists/features/";

    public ModListsTest() {
        super(
                new TestIntegrationService(new TestModuleConfiguration(TEST_BASE_PATH))
        );
    }

    @BeforeAll
    public void setup() {
        runFeature("classpath:athena/mod-lists/lists-junit.feature");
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
    void testGetLists() {
        runFeatureTest("get-lists");
    }

    @Test
    void testGetListContents() {
        runFeatureTest("get-list-contents");
    }

    @Test
    void testAccessControl() {
        runFeatureTest("access-control");
    }

    @Test
    void testCreate() {
        runFeatureTest("create");
    }

    @Test
    void testUpdate() {
        runFeatureTest("update");
    }

    @Test
    void testDelete() {
        runFeatureTest("delete");
    }

    @Test
    void testExport() {
        runFeatureTest("export");
    }

    @Test
    void testExportMarcBytePositions() {
        runFeatureTest("export-marc-byte-positions");
    }

    @Test
    void testRefresh() {
        runFeatureTest("refresh");
    }

    @Test
    void testStatisticalCodes() {
        runFeatureTest("statistical-codes");
    }

    @Test
    void testVersioning() {
        runFeatureTest("versions");
    }

    @Test
    void testEcsExport() {
        runFeatureTest("consortia/consortia-list");
    }

    @Test
    void testRequestEntityTypes() {
        runFeatureTest("request-entity-types");
    }
}
