package org.folio;

import org.folio.test.TestBaseEureka;
import org.folio.test.annotation.FolioTest;
import org.folio.test.config.TestModuleConfiguration;
import org.folio.test.services.TestIntegrationService;
import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Disabled;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfSystemProperty;

/**
 * Scenarios that entitle, upgrade or revoke platform applications, or that depend on the strict-event-validation
 * setting. A platform entitlement affects every tenant of the deployment, so these tests run on an isolated
 * environment only: they are enabled with {@code -Disolated.environment=true} and refuse to run on the shared
 * snapshot environments. Pass the strict-event-validation value of the instance under test as
 * {@code -DstrictEventValidation=true|false} and run the class once per setting. See README.md of this module.
 */
@EnabledIfSystemProperty(named = "isolated.environment", matches = "true")
@FolioTest(team = "Eureka", module = "mgr-tenant-entitlements")
class MgrTenantEntitlementsPlatformTests extends TestBaseEureka {

  private static final String TEST_BASE_PATH = "classpath:eureka/mgr-tenant-entitlements/features/";

  MgrTenantEntitlementsPlatformTests() {
    super(new TestIntegrationService(new TestModuleConfiguration(TEST_BASE_PATH)));
  }

  @BeforeAll
  void requireIsolatedEnvironment() {
    var environmentName = System.getProperty("karate.env");
    if ("snapshot".equals(environmentName) || "snapshot-2".equals(environmentName)) {
      Assertions.fail("Platform application tests are not allowed on shared snapshot environments");
    }
  }

  @Test
  void platformApplicationEntitlement() {
    runFeatureTest("platform-application-entitlement");
  }

  @Test
  void platformApplicationDependencies() {
    runFeatureTest("platform-application-dependencies");
  }

  @Test
  void platformApplicationRevocation() {
    runFeatureTest("platform-application-revocation");
  }

  @Test
  void eventDependencyEntitlement() {
    runFeatureTest("event-dependency-entitlement");
  }

  @Test
  @Disabled("MGRENTITLE-214 (joint platform and tenant change) is not published; the request contract is assumed")
  void platformJointChange() {
    runFeatureTest("platform-joint-change");
  }
}
