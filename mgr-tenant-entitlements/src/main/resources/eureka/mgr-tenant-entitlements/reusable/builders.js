function() {
  // Builders for application descriptors used by the platform application and event dependency features.
  //
  // app({ name, version, scope, dependencies, produces, consumes, moduleName })
  //   scope        - 'platform' or 'tenant' (omitted when not given)
  //   dependencies - [{ name: 'other-app', version: '^1.0.0', optional: false }]
  //   produces     - ['evt.created'] events declared in producesEvents of the module
  //   consumes     - [{ event: 'evt.created', optional: false }] events declared in consumesEvents of the module
  // The application has one module with an empty `provides`, so entitlement needs no discovery information
  // (MGRENTITLE-210) and no module has to be deployed.
  return {
    app: function(o) {
      var moduleName = o.moduleName || ('mod-' + o.name);
      var moduleId = moduleName + '-' + o.version;
      var moduleDescriptor = { id: moduleId, name: moduleName, provides: [] };
      if (o.produces) {
        moduleDescriptor.producesEvents = o.produces.map(function(event) { return { event: event }; });
      }
      if (o.consumes) {
        moduleDescriptor.consumesEvents = o.consumes;
      }
      var descriptor = {
        name: o.name,
        version: o.version,
        modules: [ { id: moduleId, name: moduleName, version: o.version } ],
        moduleDescriptors: [ moduleDescriptor ]
      };
      if (o.scope) {
        descriptor.scope = o.scope;
      }
      if (o.dependencies) {
        descriptor.dependencies = o.dependencies;
      }
      return descriptor;
    },
    id: function(name, version) {
      return name + '-' + version;
    }
  };
}
