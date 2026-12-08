@Isolated
Feature: revoke platform applications through the deployment-scoped endpoint

  # FAT-29088 / MGRENTITLE-222
  # ISOLATED ENVIRONMENT ONLY: platform entitlements and revocations affect every tenant of the deployment.
  # DELETE /entitlements/platform is published on the MGRENTITLE-222 branch of mgr-tenant-entitlements; the error
  # messages of the revoke flow are not documented yet, so rejections are asserted by status only.
  # See README.md of this module.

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
  @MGRENTITLE-222
  Scenario: an entitled platform application is revoked
    * def appName = 'it-platform-' + suffix
    * def v1 = registerApp({ name: appName, version: '1.0.0', scope: 'platform' })
    * def v2 = registerApp({ name: appName, version: '2.0.0', scope: 'platform' })

    * def entitled = run('@platformPost', { applications: [v1] })
    * match entitled.status == 201

    # while v1 is entitled another version is rejected
    * def blocked = run('@platformPost', { applications: [v2] })
    * match blocked.status == 400

    * def revoked = run('@platformDelete', { applications: [v1] })
    * match revoked.status == 200

    # v1 is gone, so another version can be entitled now
    * def entitledAgain = run('@platformPost', { applications: [v2] })
    * match entitledAgain.status == 201
    * match entitledAgain.body.platformEntitlements[0].applicationId == v2

  @Negative
  @MGRENTITLE-222
  Scenario: a revoke blocked by a dependent tenant application is rejected until that application is revoked
    * def sidecarName = 'it-app-sidecar-' + suffix
    * def tenantId = createTenant('platrev')
    * def sidecarId = registerApp({ name: sidecarName, version: '1.0.0', scope: 'platform' })
    * def sidecarV2 = registerApp({ name: sidecarName, version: '2.0.0', scope: 'platform' })
    * def tenantAppId = registerApp({ name: 'it-tenant-app-' + suffix, version: '1.0.0', dependencies: [{ name: sidecarName, version: '^1.0.0' }] })

    * def platformEntitled = run('@platformPost', { applications: [sidecarId] })
    * match platformEntitled.status == 201
    * def entitled = run('@tenantEntitle', { tenantId: tenantId, applications: [tenantAppId] })
    * match entitled.flowResponse.status == 'finished'

    * def blocked = run('@platformDelete', { applications: [sidecarId] })
    * match blocked.status == 400

    # nothing was revoked: the sidecar is still entitled, so another version is still rejected
    * def stillEntitled = run('@platformPost', { applications: [sidecarV2] })
    * match stillEntitled.status == 400

    # once the dependent tenant application is revoked the platform application can be revoked as well
    * def tenantRevoked = run('@tenantRevoke', { tenantId: tenantId, applications: [tenantAppId] })
    * match tenantRevoked.flowResponse.status == 'finished'
    * def revoked = run('@platformDelete', { applications: [sidecarId] })
    * match revoked.status == 200

  @Negative
  @MGRENTITLE-222
  Scenario: a revoke blocked by a dependent platform application is rejected until that application is revoked
    * def sidecarName = 'it-app-sidecar-' + suffix
    * def sidecarId = registerApp({ name: sidecarName, version: '1.0.0', scope: 'platform' })
    * def servicesId = registerApp({ name: 'it-app-mgr-services-' + suffix, version: '1.0.0', scope: 'platform', dependencies: [{ name: sidecarName, version: '^1.0.0' }] })

    * def entitled = run('@platformPost', { applications: [sidecarId, servicesId] })
    * match entitled.status == 201

    * def blocked = run('@platformDelete', { applications: [sidecarId] })
    * match blocked.status == 400

    # the dependent application is revoked first, then its dependency
    * def revokedDependent = run('@platformDelete', { applications: [servicesId] })
    * match revokedDependent.status == 200
    * def revokedBase = run('@platformDelete', { applications: [sidecarId] })
    * match revokedBase.status == 200

  @Positive
  @Negative
  @MGRENTITLE-222
  @Ignore
  Scenario: validating a revoke does not apply it
    # DISABLED (@Ignore) until MGRENTITLE-214 publishes validate-only platform requests. POST /entitlements/validate cannot be
    # used: it requires a tenantId (400 "tenantId must not be null"), and platform requests have no tenant.
    # The steps use the assumed @platformValidate helper; adjust it when the real contract is known.
    * def sidecarName = 'it-app-sidecar-' + suffix
    * def sidecarId = registerApp({ name: sidecarName, version: '1.0.0', scope: 'platform' })
    * def sidecarV2 = registerApp({ name: sidecarName, version: '2.0.0', scope: 'platform' })
    * def servicesId = registerApp({ name: 'it-app-mgr-services-' + suffix, version: '1.0.0', scope: 'platform', dependencies: [{ name: sidecarName, version: '^1.0.0' }] })

    * def entitled = run('@platformPost', { applications: [sidecarId, servicesId] })
    * match entitled.status == 201

    # revoking the dependent application is valid; revoking its dependency alone is not
    * def validRevoke = run('@platformValidate', { type: 'platform_revoke', applications: [servicesId] })
    * match validRevoke.status == 204
    * def blockedRevoke = run('@platformValidate', { type: 'platform_revoke', applications: [sidecarId] })
    * match blockedRevoke.status == 400

    # the valid revoke was only validated: the dependent application is still entitled, so its dependency is still blocked
    * def stillBlocked = run('@platformDelete', { applications: [sidecarId] })
    * match stillBlocked.status == 400
    * def stillEntitled = run('@platformPost', { applications: [sidecarV2] })
    * match stillEntitled.status == 400

    * def revoked = run('@platformDelete', { applications: [servicesId] })
    * match revoked.status == 200

  @Negative
  @MGRENTITLE-222
  Scenario: a revoke request with an invalid application is rejected as a whole
    * def appName = 'it-platform-' + suffix
    * def v1 = registerApp({ name: appName, version: '1.0.0', scope: 'platform' })
    * def v2 = registerApp({ name: appName, version: '2.0.0', scope: 'platform' })
    * def regularId = registerApp({ name: 'it-regular-' + suffix, version: '1.0.0' })

    * def entitled = run('@platformPost', { applications: [v1] })
    * match entitled.status == 201

    # a regular application cannot be revoked through the platform endpoint
    * def regularRevoke = run('@platformDelete', { applications: [regularId] })
    * match regularRevoke.status == 400

    # a platform application that is not entitled cannot be revoked
    * def notEntitledRevoke = run('@platformDelete', { applications: [v2] })
    * match notEntitledRevoke.status == 400

    # one invalid application rejects the whole request, so v1 stays entitled
    * def mixedRevoke = run('@platformDelete', { applications: [v1, regularId] })
    * match mixedRevoke.status == 400
    * def stillEntitled = run('@platformPost', { applications: [v2] })
    * match stillEntitled.status == 400
    * match stillEntitled.bodyText contains 'Another version of the application is already entitled'
