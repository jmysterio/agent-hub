# Status: approved 2026-12-13
# Example only. Delete once real specs exist.

Feature: Save a route to a trip
  As the rider planning a trip
  I want to save a Google Maps route link on the trip page
  So that I can open the route on my phone when I leave

  Scenario: Save a valid route link
    Given I am on the trip page for "Lake Erie Loop"
    When I paste a Google Maps route link and press Save
    Then the trip page shows an "Open route" button
    And the link is still there after I reload the page

  Scenario: Link is not a Google Maps link
    Given I am on the trip page for "Lake Erie Loop"
    When I paste "hello" and press Save
    Then I see "That doesn't look like a Google Maps link"
    And the old route link, if any, is unchanged

  Scenario: Open the route on the phone
    Given the trip "Lake Erie Loop" has a saved route link
    When I tap "Open route" on my phone
    Then the route opens in the Google Maps app
