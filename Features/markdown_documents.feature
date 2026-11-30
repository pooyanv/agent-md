Feature: Safe Markdown workspace
  A writer needs to read and change an AI-generated Markdown document without losing its source.

  Scenario: Open a supported Markdown document
    Given a writer selects an existing Markdown document
    When the document opens in the workspace
    Then its original Markdown content is available for reading and editing
    And the workspace identifies the document and its word count

  Scenario: Save an edited existing document safely
    Given a writer has changed an opened Markdown document
    When the workspace saves the document
    Then it creates a recoverable local version of the prior file before replacing it
    And it reports that the document is saved

  Scenario: Save a document under a new name
    Given a writer has a document without a file location
    When the writer chooses a supported Markdown file location and name
    Then the workspace saves the document at that location
    And later saves use that document location

  Scenario: Review source and rendered content together
    Given a Markdown document is open
    When a writer chooses the split workspace
    Then the source Markdown and its rendered document are visible together

  Scenario: Recover from a failed save
    Given a writer has changed a Markdown document
    And the selected document location cannot be written
    When the workspace attempts to save the document
    Then it keeps the writer's unsaved changes open
    And it reports that the save did not complete
