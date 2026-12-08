@Isolated
Feature: joint platform and tenant change

  # FAT-29088 / MGRENTITLE-214
  # ISOLATED ENVIRONMENT ONLY: the change upgrades a platform application for the whole deployment.
  #
  # DISABLED IN THE RUNNER until MGRENTITLE-214 is published. The request contract of a joint platform and tenant
  # change is not documented yet; the helper below isolates the ASSUMED contract so only it needs to change:
  #   PUT /entitlements/state  { tenantId, applications: [tenant applications], platformApplications: [platform applications] }
  # A successful request upgrades the platform and the tenant applications together, and a request that fails
  # validation applies none of the changes.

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
  @MGRENTITLE-214
  Scenario: a platform application and a dependent tenant application are upgraded together
    * def sidecarName = 'it-app-sidecar-' + suffix
    * def tenantAppName = 'it-tenant-app-' + suffix
    * def tenantId = createTenant('platjoint')
    * def sidecarV1 = registerApp({ name: sidecarName, version: '1.0.0', scope: 'platform' })
    * def sidecarV2 = registerApp({ name: sidecarName, version: '2.0.0', scope: 'platform' })
    * def tenantAppV1 = registerApp({ name: tenantAppName, version: '1.0.0', dependencies: [{ name: sidecarName, version: '^1.0.0' }] })
    * def tenantAppV2 = registerApp({ name: tenantAppName, version: '2.0.0', dependencies: [{ name: sidecarName, version: '^2.0.0' }] })

    * def platformEntitled = run('@platformPost', { applications: [sidecarV1] })
    * match platformEntitled.status == 201
    * def tenantEntitled = run('@tenantEntitle', { tenantId: tenantId, applications: [tenantAppV1] })
    * match tenantEntitled.flowResponse.status == 'finished'

    # neither upgrade is valid on its own: 2.0.0 breaks the tenant application, and the tenant application needs ^2.0.0
    * def platformOnly = run('@platformPut', { applications: [sidecarV2] })
    * match platformOnly.status == 400

    * def joint = run('@jointState', { tenantId: tenantId, applications: [tenantAppV2], platformApplications: [sidecarV2] })
    * match joint.status == 200
    * def jointFlow = run('@waitForFlow', { flowId: joint.body.flowId })
    * match jointFlow.flowResponse.status == 'finished'

    * def entitlements = run('@tenantEntitlements', { tenantId: tenantId })
    * match entitlements.applicationIds == ['#(tenantAppV2)']
    # the platform application was upgraded as well: its previous version is not accepted any more
    * def downgraded = run('@platformPut', { applications: [sidecarV1] })
    * match downgraded.status == 400

  @Negative
  @MGRENTITLE-214
  Scenario: a joint change that fails validation applies nothing
    * def sidecarName = 'it-app-sidecar-' + suffix
    * def tenantAppName = 'it-tenant-app-' + suffix
    * def tenantId = createTenant('platjfail')
    * def sidecarV1 = registerApp({ name: sidecarName, version: '1.0.0', scope: 'platform' })
    * def sidecarV2 = registerApp({ name: sidecarName, version: '2.0.0', scope: 'platform' })
    * def tenantAppV1 = registerApp({ name: tenantAppName, version: '1.0.0', dependencies: [{ name: sidecarName, version: '^1.0.0' }] })
    # the tenant application stays on ^1.0.0, so the joint change is incompatible
    * def tenantAppV2 = registerApp({ name: tenantAppName, version: '2.0.0', dependencies: [{ name: sidecarName, version: '^1.0.0' }] })

    * def platformEntitled = run('@platformPost', { applications: [sidecarV1] })
    * match platformEntitled.status == 201
    * def tenantEntitled = run('@tenantEntitle', { tenantId: tenantId, applications: [tenantAppV1] })
    * match tenantEntitled.flowResponse.status == 'finished'

    * def joint = run('@jointState', { tenantId: tenantId, applications: [tenantAppV2], platformApplications: [sidecarV2] })
    * match joint.status == 400

    # neither the tenant nor the platform application changed
    * def entitlements = run('@tenantEntitlements', { tenantId: tenantId })
    * match entitlements.applicationIds == ['#(tenantAppV1)']
    * def repeated = run('@platformPost', { applications: [sidecarV1] })
    * match repeated.status == 201
