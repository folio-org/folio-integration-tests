package org.folio.shared;

import org.testcontainers.containers.GenericContainer;
import org.testcontainers.containers.wait.strategy.Wait;
import org.testcontainers.utility.DockerImageName;

/**
 * Optional Mailpit SMTP server for the export email tests, started with Testcontainers.
 * <p>
 * The SMTP server must be reachable from mod-email, not only from the tests, so the container joins the Docker
 * network of the FOLIO modules (eureka-cli: {@code eureka}) under a network alias. This only works when the tests
 * run on the same Docker host as the modules.
 * <p>
 * Off by default. Enable with {@code -Dmailpit.container=true}; optional {@code -Dmailpit.network=<name>}
 * (default {@code eureka}) and {@code -Dmailpit.image=<image>} (default {@code axllent/mailpit:latest}).
 * When started it sets the system properties {@code mailpitUrl}, {@code smtpHost} and {@code smtpPort},
 * which the Karate features read.
 */
public final class MailpitContainer {

  private static final String ENABLED_PROPERTY = "mailpit.container";
  private static final String NETWORK_PROPERTY = "mailpit.network";
  private static final String IMAGE_PROPERTY = "mailpit.image";
  private static final String DEFAULT_NETWORK = "eureka";
  private static final String DEFAULT_IMAGE = "axllent/mailpit:latest";
  // Not "mailpit": a manually started Mailpit on the same network may already use that name
  private static final String NETWORK_ALIAS = "karate-mailpit";
  private static final int SMTP_PORT = 1025;
  private static final int HTTP_PORT = 8025;

  private static GenericContainer<?> container;

  private MailpitContainer() {
  }

  public static synchronized void startIfEnabled() {
    if (!Boolean.getBoolean(ENABLED_PROPERTY) || container != null) {
      return;
    }
    var network = System.getProperty(NETWORK_PROPERTY, DEFAULT_NETWORK);
    var image = System.getProperty(IMAGE_PROPERTY, DEFAULT_IMAGE);

    container = new GenericContainer<>(DockerImageName.parse(image))
      .withExposedPorts(SMTP_PORT, HTTP_PORT)
      // Join the existing modules network; Testcontainers' own network aliases only work with networks it created
      .withNetworkMode(network)
      .withCreateContainerCmdModifier(cmd -> cmd.withAliases(NETWORK_ALIAS))
      .waitingFor(Wait.forHttp("/livez").forPort(HTTP_PORT));
    container.start();

    var mailpitUrl = "http://" + container.getHost() + ":" + container.getMappedPort(HTTP_PORT);
    System.setProperty("mailpitUrl", mailpitUrl);
    System.setProperty("smtpHost", NETWORK_ALIAS);
    System.setProperty("smtpPort", String.valueOf(SMTP_PORT));
    System.out.println("Mailpit started: " + mailpitUrl + ", SMTP for the modules " + NETWORK_ALIAS + ":" + SMTP_PORT
      + " on network " + network);
  }

  public static synchronized void stop() {
    if (container != null) {
      container.stop();
      container = null;
      System.clearProperty("mailpitUrl");
      System.clearProperty("smtpHost");
      System.clearProperty("smtpPort");
    }
  }
}
