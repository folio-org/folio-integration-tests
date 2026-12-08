@SharedSafe
Feature: event dependency validation of entitlement requests (validate-only)

  # FAT-29088 / MGRENTITLE-215
  # Every consumed event must be produced by an application of the request (or, for entitle and upgrade, by an
  # application already entitled to the tenant). A missing optional producer, or a missing required producer when
  # strict-event-validation is off, only produces a warning. A missing required producer fails the request when
  # strict-event-validation is on.
  #
  # Strict mode is a setting of the mgr-tenant-entitlements instance that these tests cannot change. Run them with
  # -DstrictEventValidation=true when the instance runs with STRICT_EVENT_VALIDATION=true (default: false).
  # Shared-safe: only POST /entitlements/validate is used, so nothing is entitled and no setting is changed.

  Background:
    * url baseUrl
    * configure readTimeout = 3000000
    * def keycloakResponse = callonce read('classpath:common/eureka/keycloak.feature@getKeycloakMasterToken')
    * def masterToken = keycloakResponse.response.access_token
    * def helpers = 'classpath:eureka/mgr-tenant-entitlements/reusable/platform-helpers.feature'
    * def builders = call read('classpath:eureka/mgr-tenant-entitlements/reusable/builders.js')
    * def suffix = nowMillis() + '-' + uuid().substring(0, 4)
    * def validator = 'EventDependencyValidator'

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
  @MGRENTITLE-215
  Scenario Outline: consumed events produced inside the request are matched (<type>)
    * def event = 'evt.matched.' + suffix
    * def tenantId = createTenant('evtmatch')
    * def producerId = registerApp({ name: 'it-producer-' + suffix, version: '1.0.0', produces: [event] })
    * def consumerId = registerApp({ name: 'it-consumer-' + suffix, version: '1.0.0', consumes: [{ event: event, optional: false }] })

    * def validated = run('@tenantValidate', { type: '<type>', validator: validator, tenantId: tenantId, applications: [producerId, consumerId] })
    * match validated.status == 204

    Examples:
      | type    |
      | entitle |
      | state   |

  @Positive
  @MGRENTITLE-215
  Scenario Outline: a missing optional producer only warns, with strict validation on or off (<type>)
    * def tenantId = createTenant('evtopt')
    * def consumerId = registerApp({ name: 'it-optional-' + suffix, version: '1.0.0', consumes: [{ event: 'evt.optional.missing.' + suffix, optional: true }] })

    * def validated = run('@tenantValidate', { type: '<type>', validator: validator, tenantId: tenantId, applications: [consumerId] })
    * match validated.status == 204

    Examples:
      | type    |
      | entitle |
      | state   |

  @Positive
  @Negative
  @MGRENTITLE-215
  Scenario Outline: a missing required producer only warns when strict validation is off and fails it when on (<type>)
    * def event = 'evt.required.missing.' + suffix
    * def tenantId = createTenant('evtreq')
    * def consumerId = registerApp({ name: 'it-required-' + suffix, version: '1.0.0', consumes: [{ event: event, optional: false }] })

    * def validated = run('@tenantValidate', { type: '<type>', validator: validator, tenantId: tenantId, applications: [consumerId] })
    * def expectedStatus = strictEventValidation ? 400 : 204
    * match validated.status == expectedStatus
    # the failure names the missing event and the consuming application
    * eval
      """
      if (strictEventValidation) {
        var text = validated.bodyText;
        if (text.indexOf('Consumed events without producers found: ' + event) < 0) karate.fail('Unexpected response: ' + text);
        if (text.indexOf(consumerId) < 0) karate.fail('The response does not name ' + consumerId + ': ' + text);
      }
      """

    Examples:
      | type    |
      | entitle |
      | state   |
