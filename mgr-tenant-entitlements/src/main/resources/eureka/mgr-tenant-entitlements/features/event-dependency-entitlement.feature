@Isolated
Feature: event dependencies during entitlement

  # FAT-29088 AC2 / MGRENTITLE-215, MGRENTITLE-212
  # ISOLATED ENVIRONMENT ONLY: the platform application scenario entitles a platform application, and the outcome of
  # the missing required producer scenario depends on the STRICT_EVENT_VALIDATION setting of the instance.
  # Run the feature once per setting and pass the same value to the tests:
  #   -DstrictEventValidation=false   (instance started with STRICT_EVENT_VALIDATION=false, the default)
  #   -DstrictEventValidation=true    (instance started with STRICT_EVENT_VALIDATION=true)
  # Event dependency validation must be enabled on the instance. See README.md of this module.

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
    # the failure reported when a required consumed event has no producer: it names the event and the consumer
    * def assertMissingProducer =
      """
      function(text, event, applicationId) {
        if (text.indexOf('Consumed events without producers found: ' + event) < 0) karate.fail('Unexpected response: ' + text);
        if (text.indexOf(applicationId) < 0) karate.fail('The response does not name ' + applicationId + ': ' + text);
      }
      """

  @Positive
  @MGRENTITLE-215
  Scenario: a consumed event produced by an already entitled application is matched
    * def event = 'evt.matched.' + suffix
    * def tenantId = createTenant('evtent')
    * def producerId = registerApp({ name: 'it-producer-' + suffix, version: '1.0.0', produces: [event] })
    * def consumerId = registerApp({ name: 'it-consumer-' + suffix, version: '1.0.0', consumes: [{ event: event, optional: false }] })

    * def producerEntitled = run('@tenantEntitle', { tenantId: tenantId, applications: [producerId] })
    * match producerEntitled.flowResponse.status == 'finished'

    # the producer is entitled to the tenant, so the consumer is entitled with strict validation on or off
    * def consumerEntitled = run('@tenantEntitle', { tenantId: tenantId, applications: [consumerId] })
    * match consumerEntitled.flowResponse.status == 'finished'
    * def entitlements = run('@tenantEntitlements', { tenantId: tenantId })
    * match entitlements.applicationIds contains only ['#(producerId)', '#(consumerId)']

  @Positive
  @MGRENTITLE-215
  Scenario: a missing optional producer only warns and the application is entitled
    * def tenantId = createTenant('evtopt')
    * def consumerId = registerApp({ name: 'it-optional-' + suffix, version: '1.0.0', consumes: [{ event: 'evt.optional.missing.' + suffix, optional: true }] })

    * def entitled = run('@tenantEntitle', { tenantId: tenantId, applications: [consumerId] })
    * match entitled.flowResponse.status == 'finished'
    * def entitlements = run('@tenantEntitlements', { tenantId: tenantId })
    * match entitlements.applicationIds == ['#(consumerId)']

  @Positive
  @Negative
  @MGRENTITLE-215
  Scenario: a missing required producer only warns with strict validation off and fails the entitlement with it on
    * def event = 'evt.required.missing.' + suffix
    * def tenantId = createTenant('evtreq')
    * def consumerId = registerApp({ name: 'it-required-' + suffix, version: '1.0.0', consumes: [{ event: event, optional: false }] })

    * def submitted = run('@tenantEntitleRaw', { tenantId: tenantId, applications: [consumerId], async: false })
    * def expectedStatus = strictEventValidation ? 400 : 201
    * match submitted.status == expectedStatus

    # strict validation on: the request is rejected, naming the event, and nothing is entitled
    * if (strictEventValidation) assertMissingProducer(submitted.bodyText, event, consumerId)

    # strict validation off: warning only, the entitlement proceeds and finishes
    * def flow = strictEventValidation ? null : run('@waitForFlow', { flowId: submitted.body.flowId })
    * eval if (!strictEventValidation && flow.flowResponse.status != 'finished') karate.fail('Entitlement flow ended in ' + flow.flowResponse.status)

    * def entitlements = run('@tenantEntitlements', { tenantId: tenantId })
    * def expectedApplicationIds = strictEventValidation ? [] : [consumerId]
    * match entitlements.applicationIds == expectedApplicationIds

  @Positive
  @Negative
  @MGRENTITLE-212
  @MGRENTITLE-215
  Scenario: events produced by an entitled platform application satisfy a tenant application that depends on it
    * def event = 'evt.platform.' + suffix
    * def platformName = 'it-platform-events-' + suffix
    * def tenantId = createTenant('evtplat')
    * def platformId = registerApp({ name: platformName, version: '1.0.0', scope: 'platform', produces: [event] })
    * def consumerId = registerApp({ name: 'it-platform-consumer-' + suffix, version: '1.0.0', dependencies: [{ name: platformName, version: '^1.0.0' }], consumes: [{ event: event, optional: false }] })

    * def platformEntitled = run('@platformPost', { applications: [platformId] })
    * match platformEntitled.status == 201

    * def entitled = run('@tenantEntitle', { tenantId: tenantId, applications: [consumerId] })
    * match entitled.flowResponse.status == 'finished'
    * def entitlements = run('@tenantEntitlements', { tenantId: tenantId })
    * match entitlements.applicationIds == ['#(consumerId)']
