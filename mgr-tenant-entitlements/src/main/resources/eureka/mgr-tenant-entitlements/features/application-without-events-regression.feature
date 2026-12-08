@SharedSafe
Feature: applications without event declarations keep entitling, upgrading and revoking as before

  # FAT-29088 AC4 / MGRENTITLE-215
  # Regression: modules that declare neither producesEvents nor consumesEvents must not be affected by event
  # dependency validation, whatever the strict-event-validation setting is. Only tenant entitlements are changed,
  # on a tenant created for the scenario, so this feature is safe on shared environments.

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
  @Regression
  Scenario: an application without event declarations is entitled, upgraded and revoked
    * def appName = 'it-noevents-' + suffix
    * def tenantId = createTenant('noevents')
    * def appV1 = registerApp({ name: appName, version: '1.0.0' })
    * def appV2 = registerApp({ name: appName, version: '2.0.0' })

    # the event dependency validator has nothing to check for any request type
    * def validatedEntitle = run('@tenantValidate', { type: 'entitle', validator: 'EventDependencyValidator', tenantId: tenantId, applications: [appV1] })
    * match validatedEntitle.status == 204
    * def validatedState = run('@tenantValidate', { type: 'state', validator: 'EventDependencyValidator', tenantId: tenantId, applications: [appV1] })
    * match validatedState.status == 204

    # entitle
    * def entitled = run('@tenantEntitle', { tenantId: tenantId, applications: [appV1] })
    * match entitled.flowResponse.status == 'finished'
    * def afterEntitle = run('@tenantEntitlements', { tenantId: tenantId })
    * match afterEntitle.applicationIds == ['#(appV1)']

    # upgrade
    * def upgraded = run('@tenantUpgrade', { tenantId: tenantId, applications: [appV2] })
    * match upgraded.flowResponse.status == 'finished'
    * def afterUpgrade = run('@tenantEntitlements', { tenantId: tenantId })
    * match afterUpgrade.applicationIds == ['#(appV2)']

    # revoke
    * def revoked = run('@tenantRevoke', { tenantId: tenantId, applications: [appV2] })
    * match revoked.flowResponse.status == 'finished'
    * def afterRevoke = run('@tenantEntitlements', { tenantId: tenantId })
    * match afterRevoke.applicationIds == []

  @Positive
  @Regression
  Scenario: applying a desired state of applications without event declarations still entitles, upgrades and revokes
    * def appName = 'it-noevents-state-' + suffix
    * def tenantId = createTenant('noevstate')
    * def appV1 = registerApp({ name: appName, version: '1.0.0' })
    * def appV2 = registerApp({ name: appName, version: '2.0.0' })

    * def entitled = run('@tenantStateRaw', { tenantId: tenantId, applications: [appV1] })
    * match entitled.status == 200
    * def entitledFlow = run('@waitForFlow', { flowId: entitled.body.flowId })
    * match entitledFlow.flowResponse.status == 'finished'

    * def upgraded = run('@tenantStateRaw', { tenantId: tenantId, applications: [appV2] })
    * match upgraded.status == 200
    * def upgradedFlow = run('@waitForFlow', { flowId: upgraded.body.flowId })
    * match upgradedFlow.flowResponse.status == 'finished'
    * def afterUpgrade = run('@tenantEntitlements', { tenantId: tenantId })
    * match afterUpgrade.applicationIds == ['#(appV2)']
