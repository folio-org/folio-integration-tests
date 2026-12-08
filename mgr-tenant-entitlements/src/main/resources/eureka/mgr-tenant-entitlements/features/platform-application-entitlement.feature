@Isolated
Feature: entitle and upgrade platform applications through the deployment-scoped endpoint

  # FAT-29088 / MGRENTITLE-213, MGRENTITLE-214
  # ISOLATED ENVIRONMENT ONLY: a platform entitlement affects every tenant of the deployment. Applications use
  # random names and are revoked and deleted after each scenario, but the scenarios must not share an environment
  # with other test runs. See README.md of this module.

  Background:
    * url baseUrl
    * configure readTimeout = 3000000
    * def keycloakResponse = callonce read('classpath:common/eureka/keycloak.feature@getKeycloakMasterToken')
    * def masterToken = keycloakResponse.response.access_token
    * def helpers = 'classpath:eureka/mgr-tenant-entitlements/reusable/platform-helpers.feature'
    * def builders = call read('classpath:eureka/mgr-tenant-entitlements/reusable/builders.js')
    * def suffix = nowMillis() + '-' + uuid().substring(0, 4)

    * def createdAppIds = []
    * def platformEntitledIds = []
    * def createdTenantIds = []
    * def run =
      """
      function(tag, arg) {
        arg.masterToken = karate.get('masterToken');
        return karate.call(karate.get('helpers') + tag, arg);
      }
      """
    * def registerApp =
      """
      function(o) {
        var r = run('@registerApp', { descriptor: karate.get('builders').app(o) });
        karate.appendTo('createdAppIds', r.applicationId);
        if (o.scope == 'platform') {
          karate.appendTo('platformEntitledIds', r.applicationId);
        }
        return r.applicationId;
      }
      """
    * def createTenant =
      """
      function(prefix) {
        var id = uuid();
        karate.call('classpath:common/eureka/tenant.feature@create', { tenantId: id, tenantName: prefix + nowMillis() });
        karate.appendTo('createdTenantIds', id);
        return id;
      }
      """
    * configure afterScenario =
      """
      function() {
        run('@cleanup', {
          tenantIds: karate.get('createdTenantIds'),
          platformApplicationIds: karate.get('platformEntitledIds'),
          applicationIds: karate.get('createdAppIds')
        });
      }
      """

  @Positive
  @Negative
  @MGRENTITLE-213
  Scenario: entitle is idempotent, a second version is rejected and an upgrade replaces the entitled version
    * def appName = 'it-platform-' + suffix
    # several versions of the same platform application are registered (MGRAPPS-132)
    * def v1 = registerApp({ name: appName, version: '1.0.0', scope: 'platform' })
    * def v2 = registerApp({ name: appName, version: '2.0.0', scope: 'platform' })

    * def entitled = run('@platformPost', { applications: [v1] })
    * match entitled.status == 201
    * match entitled.body.totalRecords == 1
    * match entitled.body.platformEntitlements[0].applicationId == v1
    * match entitled.body.flowId == '#uuid'

    # repeating the identical request succeeds
    * def repeated = run('@platformPost', { applications: [v1] })
    * match repeated.status == 201
    * match repeated.body.platformEntitlements[0].applicationId == v1

    # a second version cannot be entitled next to the first one
    * def secondVersion = run('@platformPost', { applications: [v2] })
    * match secondVersion.status == 400
    * match secondVersion.bodyText contains 'Another version of the application is already entitled'

    # the upgrade replaces the entitled version
    * def upgraded = run('@platformPut', { applications: [v2] })
    * match upgraded.status == 200
    * match upgraded.body.platformEntitlements[0].applicationId == v2
    * match upgraded.body.flowId == '#uuid'

    # repeating the identical upgrade succeeds
    * def repeatedUpgrade = run('@platformPut', { applications: [v2] })
    * match repeatedUpgrade.status == 200

    # the entitled version cannot be replaced by a lower one
    * def downgraded = run('@platformPut', { applications: [v1] })
    * match downgraded.status == 400
    * match downgraded.bodyText contains 'Invalid applications provided for platform upgrade'

    # platform applications never get a tenant entitlement
    * def platformEntitlements = run('@applicationEntitlements', { applicationId: v2 })
    * match platformEntitlements.totalRecords == 0

  @Positive
  @MGRENTITLE-213
  Scenario: platform applications of one request are entitled in dependency order
    * def baseName = 'it-platform-base-' + suffix
    * def dependentName = 'it-platform-dependent-' + suffix
    * def baseId = registerApp({ name: baseName, version: '1.0.0', scope: 'platform' })
    * def dependentId = registerApp({ name: dependentName, version: '1.0.0', scope: 'platform', dependencies: [{ name: baseName, version: '^1.0.0' }] })

    # the required dependency is not entitled yet
    * def withoutDependency = run('@platformPost', { applications: [dependentId] })
    * match withoutDependency.status == 400
    * match withoutDependency.bodyText contains 'The following platform application dependencies must be entitled first'

    # the request lists the dependent first; the dependency still goes first
    * def entitled = run('@platformPost', { applications: [dependentId, baseId] })
    * match entitled.status == 201
    * match entitled.body.totalRecords == 2

  @Negative
  @MGRENTITLE-213
  Scenario: a failed validation applies nothing
    * def appName = 'it-platform-' + suffix
    * def v1 = registerApp({ name: appName, version: '1.0.0', scope: 'platform' })
    * def v2 = registerApp({ name: appName, version: '2.0.0', scope: 'platform' })
    * def regularId = registerApp({ name: 'it-regular-' + suffix, version: '1.0.0' })

    * def rejected = run('@platformPost', { applications: [v1, regularId] })
    * match rejected.status == 400

    # v1 was not entitled by the rejected request: another version can be entitled and no version conflict is reported
    * def entitled = run('@platformPost', { applications: [v2] })
    * match entitled.status == 201
    * match entitled.body.platformEntitlements[0].applicationId == v2

  @Positive
  @MGRENTITLE-214
  @Ignore
  Scenario: validate-only platform requests do not change the entitled versions
    # DISABLED (@Ignore) until MGRENTITLE-214 publishes validate-only platform requests. POST /entitlements/validate cannot be
    # used: it requires a tenantId (400 "tenantId must not be null"), and platform requests have no tenant.
    # The steps use the assumed @platformValidate helper; adjust it when the real contract is known.
    * def appName = 'it-platform-' + suffix
    * def v1 = registerApp({ name: appName, version: '1.0.0', scope: 'platform' })
    * def v2 = registerApp({ name: appName, version: '2.0.0', scope: 'platform' })
    * def v3 = registerApp({ name: appName, version: '3.0.0', scope: 'platform' })

    * def validatedEntitle = run('@platformValidate', { type: 'platform_entitle', applications: [v1] })
    * match validatedEntitle.status == 204

    # v1 was only validated, so v2 can be entitled without a version conflict
    * def entitled = run('@platformPost', { applications: [v2] })
    * match entitled.status == 201

    * def validatedUpgrade = run('@platformValidate', { type: 'platform_upgrade', applications: [v3] })
    * match validatedUpgrade.status == 204

    # the upgrade was only validated, so the identical entitle request for v2 is still accepted
    * def stillEntitled = run('@platformPost', { applications: [v2] })
    * match stillEntitled.status == 201

    # an upgrade to the entitled version's lower sibling is invalid
    * def validatedLower = run('@platformValidate', { type: 'platform_upgrade', applications: [v1] })
    * match validatedLower.status == 400
