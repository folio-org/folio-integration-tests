@Isolated
Feature: tenant applications depending on platform applications (app-sidecar, app-mgr-services)

  # FAT-29088 / MODSIDECAR-230, MGRAPPS-130, MGRAPPS-131, MGRENTITLE-211, MGRENTITLE-212, MGRENTITLE-213, MGRTENANT-107
  # ISOLATED ENVIRONMENT ONLY: platform applications are entitled for the whole deployment. The applications below
  # model app-sidecar and app-mgr-services with random names, so they never clash with the real platform
  # applications, but entitling them still changes the platform state. See README.md of this module.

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
  @MGRENTITLE-212
  Scenario: a tenant application is entitled only while the platform application it depends on is entitled
    * def sidecarName = 'it-app-sidecar-' + suffix
    * def tenantAppName = 'it-tenant-app-' + suffix
    * def tenantId = createTenant('platdep')
    * def sidecarId = registerApp({ name: sidecarName, version: '1.0.0', scope: 'platform' })
    * def tenantAppId = registerApp({ name: tenantAppName, version: '1.0.0', dependencies: [{ name: sidecarName, version: '^1.0.0' }] })

    # the platform application is registered but not entitled: the tenant application is rejected
    * def rejected = run('@tenantEntitleRaw', { tenantId: tenantId, applications: [tenantAppId], async: false })
    * match rejected.status == 400
    * def afterRejection = run('@tenantEntitlements', { tenantId: tenantId })
    * match afterRejection.applicationIds == []

    # once the platform application is entitled, the same request is accepted
    * def platformEntitled = run('@platformPost', { applications: [sidecarId] })
    * match platformEntitled.status == 201

    * def entitled = run('@tenantEntitle', { tenantId: tenantId, applications: [tenantAppId] })
    * match entitled.flowResponse.status == 'finished'

    # the platform application does not show up in the tenant entitlements
    * def afterEntitle = run('@tenantEntitlements', { tenantId: tenantId })
    * match afterEntitle.applicationIds == ['#(tenantAppId)']
    * def platformEntitlements = run('@applicationEntitlements', { applicationId: sidecarId })
    * match platformEntitlements.totalRecords == 0

    # the tenant application can be upgraded while the platform application stays in range
    * def tenantAppV2 = registerApp({ name: tenantAppName, version: '1.1.0', dependencies: [{ name: sidecarName, version: '^1.0.0' }] })
    * def upgraded = run('@tenantUpgrade', { tenantId: tenantId, applications: [tenantAppV2] })
    * match upgraded.flowResponse.status == 'finished'

  @Negative
  @MGRENTITLE-213
  Scenario: a platform upgrade that breaks a dependent tenant application is rejected
    * def sidecarName = 'it-app-sidecar-' + suffix
    * def tenantId = createTenant('platupg')
    * def sidecarV1 = registerApp({ name: sidecarName, version: '1.0.0', scope: 'platform' })
    * def sidecarV11 = registerApp({ name: sidecarName, version: '1.1.0', scope: 'platform' })
    * def sidecarV2 = registerApp({ name: sidecarName, version: '2.0.0', scope: 'platform' })
    * def tenantAppId = registerApp({ name: 'it-tenant-app-' + suffix, version: '1.0.0', dependencies: [{ name: sidecarName, version: '^1.0.0' }] })

    * def platformEntitled = run('@platformPost', { applications: [sidecarV1] })
    * match platformEntitled.status == 201
    * def entitled = run('@tenantEntitle', { tenantId: tenantId, applications: [tenantAppId] })
    * match entitled.flowResponse.status == 'finished'

    # 2.0.0 is outside the range required by the tenant application
    * def incompatible = run('@platformPut', { applications: [sidecarV2] })
    * match incompatible.status == 400
    * match incompatible.bodyText contains 'Platform application upgrade is incompatible with dependent applications'

    # 1.1.0 is inside the range; the upgrade replaces the entitled version
    * def compatible = run('@platformPut', { applications: [sidecarV11] })
    * match compatible.status == 200
    * match compatible.body.platformEntitlements[0].applicationId == sidecarV11

  @Negative
  @MGRENTITLE-213
  Scenario: a platform upgrade that breaks a dependent platform application is rejected
    * def sidecarName = 'it-app-sidecar-' + suffix
    * def servicesName = 'it-app-mgr-services-' + suffix
    * def sidecarV1 = registerApp({ name: sidecarName, version: '1.0.0', scope: 'platform' })
    * def sidecarV2 = registerApp({ name: sidecarName, version: '2.0.0', scope: 'platform' })
    * def servicesId = registerApp({ name: servicesName, version: '1.0.0', scope: 'platform', dependencies: [{ name: sidecarName, version: '^1.0.0' }] })

    * def entitled = run('@platformPost', { applications: [sidecarV1, servicesId] })
    * match entitled.status == 201
    * match entitled.body.totalRecords == 2

    * def incompatible = run('@platformPut', { applications: [sidecarV2] })
    * match incompatible.status == 400
    * match incompatible.bodyText contains 'Platform application upgrade is incompatible with dependent applications'

    # the dependent platform application is upgraded in the same request, so its new version is checked instead
    * def servicesV2 = registerApp({ name: servicesName, version: '2.0.0', scope: 'platform', dependencies: [{ name: sidecarName, version: '^2.0.0' }] })
    * def upgraded = run('@platformPut', { applications: [sidecarV2, servicesV2] })
    * match upgraded.status == 200
    * match upgraded.body.totalRecords == 2
