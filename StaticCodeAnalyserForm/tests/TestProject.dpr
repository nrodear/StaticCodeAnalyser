program TestProject;

// CLI-Lauf: Console-Subsystem (DUnitX-Console-Logger braucht stdout).
// TestInsight-Lauf: GUI-Subsystem (sonst flackert beim Start ein cmd-Fenster
// auf, da Windows fuer Console-Apps die ohne Parent-Console starten eine
// neue Console allokiert). Der TestInsight-Pfad endet mit Halt(0) und
// Exit-Code 0 (siehe begin-Block unten).
{$IFNDEF TESTINSIGHT}
{$APPTYPE CONSOLE}
{$ENDIF}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  {$IFDEF TESTINSIGHT}
  TestInsight.DUnitX,
  {$ELSE}
  DUnitX.Loggers.Console,
  DUnitX.Loggers.XML.NUnit,
  {$ENDIF }
  DUnitX.TestFramework,
  uTestSrcBuilder in 'uTestSrcBuilder.pas',
  uTestDetectorUtils in 'uTestDetectorUtils.pas',
  uTestConfidenceFilter in 'uTestConfidenceFilter.pas',
  uTestConfidencePipeline in 'uTestConfidencePipeline.pas',
  uTestEvidenceTiering in 'uTestEvidenceTiering.pas',
  uTestPathOverrides in 'uTestPathOverrides.pas',
  uTestCFG in 'uTestCFG.pas',
  uTestParallelScan in 'uTestParallelScan.pas',
  uTestTAstNode in 'uTestTAstNode.pas',
  uTestAstSpans in 'uTestAstSpans.pas',
  uTestBaselineScope in 'uTestBaselineScope.pas',
  uTestBaselineSetContextHash in 'uTestBaselineSetContextHash.pas',
  uTestBaselineMetricFingerprint in 'uTestBaselineMetricFingerprint.pas',
  uTestBaselineJson in 'uTestBaselineJson.pas',
  uTestBaselineCounting in 'uTestBaselineCounting.pas',
  uTestSourceLineEdit in 'uTestSourceLineEdit.pas',
  uTestFileTextCache in 'uTestFileTextCache.pas',
  uTestRegExCache in 'uTestRegExCache.pas',
  uTestParserReviewC in 'uTestParserReviewC.pas',
  uTestDetectorUtilsText in 'uTestDetectorUtilsText.pas',
  uTestConfigPass in 'uTestConfigPass.pas',
  uTestEditorCommand in 'uTestEditorCommand.pas',
  uTestDfmLexer in 'uTestDfmLexer.pas',
  uTestDfmParser in 'uTestDfmParser.pas',
  uTestDfmQualifiedValue in 'uTestDfmQualifiedValue.pas',
  uTestDfmBinaryReader in 'uTestDfmBinaryReader.pas',
  uTestDfmPropValue in 'uTestDfmPropValue.pas',
  uTestDfmDefaultName in 'uTestDfmDefaultName.pas',
  uTestDfmHardcodedCaption in 'uTestDfmHardcodedCaption.pas',
  uTestDfmHardcodedDbCreds in 'uTestDfmHardcodedDbCreds.pas',
  uTestDfmDuplicateBinding in 'uTestDfmDuplicateBinding.pas',
  uTestDfmDeadEvent in 'uTestDfmDeadEvent.pas',
  uTestDfmOrphanHandler in 'uTestDfmOrphanHandler.pas',
  uTestDfmEmptyBoundEvent in 'uTestDfmEmptyBoundEvent.pas',
  uTestDfmSchemaMismatch in 'uTestDfmSchemaMismatch.pas',
  uTestDfmCircularDataSource in 'uTestDfmCircularDataSource.pas',
  uTestDfmSqlFromUserInput in 'uTestDfmSqlFromUserInput.pas',
  uTestDfmRequiredField in 'uTestDfmRequiredField.pas',
  uTestDfmFieldTypeMismatch in 'uTestDfmFieldTypeMismatch.pas',
  uTestDfmTabOrderConflict in 'uTestDfmTabOrderConflict.pas',
  uTestDfmForbiddenClass in 'uTestDfmForbiddenClass.pas',
  uTestDfmDbInUiForm in 'uTestDfmDbInUiForm.pas',
  uTestDfmCrossFormCoupling in 'uTestDfmCrossFormCoupling.pas',
  uTestDfmComponentUnused in 'uTestDfmComponentUnused.pas',
  uTestDfmLayerViolation in 'uTestDfmLayerViolation.pas',
  uTestDfmGodHandler in 'uTestDfmGodHandler.pas',
  uTestDfmActionMismatch in 'uTestDfmActionMismatch.pas',
  uTestFindingHelper in 'uTestFindingHelper.pas',
  uTestLeakDetector in 'uTestLeakDetector.pas',
  uTestSQLInjection in 'uTestSQLInjection.pas',
  uTestHardcodedSecret in 'uTestHardcodedSecret.pas',
  uTestHardcodedPath in 'uTestHardcodedPath.pas',
  uTestHardcodedIpAddress in 'uTestHardcodedIpAddress.pas',
  uTestHardcodedIpInConfig in 'uTestHardcodedIpInConfig.pas',
  uTestLoopPastHighBound in 'uTestLoopPastHighBound.pas',
  uTestLoopBoundScanText in 'uTestLoopBoundScanText.pas',
  uTestFunctionNameResult in 'uTestFunctionNameResult.pas',
  uTestFuncNameScanText in 'uTestFuncNameScanText.pas',
  uTestFormatterMarker in 'uTestFormatterMarker.pas',
  uTestIpAddressScanKit in 'uTestIpAddressScanKit.pas',
  uTestIpAddressScanGrammar in 'uTestIpAddressScanGrammar.pas',
  uTestIpAddressScanClasses in 'uTestIpAddressScanClasses.pas',
  uTestIpAddressScanPascal in 'uTestIpAddressScanPascal.pas',
  uTestIpAddressScanIni in 'uTestIpAddressScanIni.pas',
  uTestFormatMismatch in 'uTestFormatMismatch.pas',
  uTestUnusedUses in 'uTestUnusedUses.pas',
  uTestUnusedUsesIdents in 'uTestUnusedUsesIdents.pas',
  uTestUnusedUsesSuchtext in 'uTestUnusedUsesSuchtext.pas',
  uTestEmptyExcept in 'uTestEmptyExcept.pas',
  uTestEmptyMethod in 'uTestEmptyMethod.pas',
  uTestDuplicate in 'uTestDuplicate.pas',
  uTestFuzzyComboSearch in 'uTestFuzzyComboSearch.pas',
  uTestFilterComboReduce in 'uTestFilterComboReduce.pas',
  uTestFindingSorter in 'uTestFindingSorter.pas',
  uTestDetectorInfoExport in 'uTestDetectorInfoExport.pas',
  uTestFindingsWorkbenchExport in 'uTestFindingsWorkbenchExport.pas',
  uTestExport in 'uTestExport.pas',
  uTestDebugOutput in 'uTestDebugOutput.pas',
  uTestTodoComment in 'uTestTodoComment.pas',
  uTestCodeMetrics in 'uTestCodeMetrics.pas',
  uTestSafetyChecks in 'uTestSafetyChecks.pas',
  uTestDeadCodeParser in 'uTestDeadCodeParser.pas',
  uTestComboChecks in 'uTestComboChecks.pas',
  uTestParserRobustness in 'uTestParserRobustness.pas',
  uTestGoldenCorpus in 'uTestGoldenCorpus.pas',
  uTestLexerConditionals in 'uTestLexerConditionals.pas',
  uTestPerformance in 'uTestPerformance.pas',
  uTestRuleCatalog in 'uTestRuleCatalog.pas',
  uTestRuleOverlay in 'uTestRuleOverlay.pas',
  uTestFixHint in 'uTestFixHint.pas',
  uTestLocalization in 'uTestLocalization.pas',
  uTestExportSARIF in 'uTestExportSARIF.pas',
  uTestFindingFingerprint in 'uTestFindingFingerprint.pas',
  uTestExportSonarGeneric in 'uTestExportSonarGeneric.pas',
  uTestExportHtml in 'uTestExportHtml.pas',
  uTestExportHtmlRowAttrs in 'uTestExportHtmlRowAttrs.pas',
  // Die CLI-Unit liegt ausserhalb des Test-Suchpfads (..\sources\Console
  // steht nicht in DCC_UnitSearchPath) - deshalb mit explizitem Pfad.
  uConsoleRunner in '..\sources\Console\uConsoleRunner.pas',
  uTestConsoleExitCode in 'uTestConsoleExitCode.pas',
  uTestConsoleParseArgs in 'uTestConsoleParseArgs.pas',
  uTestDetectorTimings in 'uTestDetectorTimings.pas',
  uTestExportSarifDiagnostics in 'uTestExportSarifDiagnostics.pas',
  uTestExportSonarTextRange in 'uTestExportSonarTextRange.pas',
  uTestExportSonarRoundtrip in 'uTestExportSonarRoundtrip.pas',
  uTestContrastColor in 'uTestContrastColor.pas',
  uTestUiElementRegistry in 'uTestUiElementRegistry.pas',
  uTestSonarPush in 'uTestSonarPush.pas',
  uTestYamlSubsetParser in 'uTestYamlSubsetParser.pas',
  uTestCustomRuleDetector in 'uTestCustomRuleDetector.pas',
  uTestConcatToFormat in 'uTestConcatToFormat.pas',
  uTestCrashDiag in 'uTestCrashDiag.pas',
  uTestLinuxParity in 'uTestLinuxParity.pas',
  uTestWithStatement in 'uTestWithStatement.pas',
  uTestGotoStatement in 'uTestGotoStatement.pas',
  uTestTabulationCharacter in 'uTestTabulationCharacter.pas',
  uTestTooLongLine in 'uTestTooLongLine.pas',
  uTestTrailingWhitespace in 'uTestTrailingWhitespace.pas',
  uTestReversedForRange in 'uTestReversedForRange.pas',
  uTestSelfAssignment in 'uTestSelfAssignment.pas',
  uTestSelfAssignMemberPath in 'uTestSelfAssignMemberPath.pas',
  uTestVirtualCallInCtor in 'uTestVirtualCallInCtor.pas',
  uTestLengthUnderflow in 'uTestLengthUnderflow.pas',
  uTestSourceEncoding in 'uTestSourceEncoding.pas',
  uTestProjectFiles in 'uTestProjectFiles.pas',
  uTestNotIncludedInProject in 'uTestNotIncludedInProject.pas',
  uTestProjectDesignerFacts in 'uTestProjectDesignerFacts.pas',
  uTestProjectDesignerRefs in 'uTestProjectDesignerRefs.pas',
  uTestFilterExprFacts in 'uTestFilterExprFacts.pas',
  uTestDataSetFilterInjection in 'uTestDataSetFilterInjection.pas',
  uTestIdeNotifierExceptionEscape in 'uTestIdeNotifierExceptionEscape.pas',
  uTestStrictUtf8FileRead in 'uTestStrictUtf8FileRead.pas',
  uTestOwnershipSinks in 'uTestOwnershipSinks.pas',
  uTestVisibilityCheck in 'uTestVisibilityCheck.pas',
  uTestSynchronizeInDestructor in 'uTestSynchronizeInDestructor.pas',
  uTestLockWithoutTryFinally in 'uTestLockWithoutTryFinally.pas',
  uTestRefactorInfo in 'uTestRefactorInfo.pas',
  uTestRefactorInfoBuilder in 'uTestRefactorInfoBuilder.pas',
  uTestRefactorConcat in 'uTestRefactorConcat.pas',
  uTestSourcePlaces in 'uTestSourcePlaces.pas',
  uTestSourcePlacesTypes in 'uTestSourcePlacesTypes.pas',
  uTestFindingActions in 'uTestFindingActions.pas',
  uTestFindingActionMenu in 'uTestFindingActionMenu.pas',
  uTestFindingMenuCompact in 'uTestFindingMenuCompact.pas',
  uTestContextActions in 'uTestContextActions.pas',
  uTestContextActionMenu in 'uTestContextActionMenu.pas',
  uTestEditorContextModel in 'uTestEditorContextModel.pas',
  uTestEditorBulbGeometry in 'uTestEditorBulbGeometry.pas',
  uTestEditorFindingStore in 'uTestEditorFindingStore.pas',
  uTestFindingCopy in 'uTestFindingCopy.pas',
  uTestFixArgs in 'uTestFixArgs.pas',
  uTestFindingKeyPolicy in 'uTestFindingKeyPolicy.pas',
  uTestBulbDecision in 'uTestBulbDecision.pas',
  uTestBulbLineMap in 'uTestBulbLineMap.pas',
  uTestFindingSourcePick in 'uTestFindingSourcePick.pas',
  uTestProjectFileNav in 'uTestProjectFileNav.pas',
  uTestFindingFileIndex in 'uTestFindingFileIndex.pas',
  uTestMarkerTarget in 'uTestMarkerTarget.pas',
  uTestPerfHotspots in 'uTestPerfHotspots.pas',
  uTestConcurrencyExt in 'uTestConcurrencyExt.pas',
  uTestEngineApi in 'uTestEngineApi.pas',
  uTestStaticFiles in 'uTestStaticFiles.pas',
  uTestRestHttpSecurity in 'uTestRestHttpSecurity.pas',
  uTestPublicMemberWithoutDoc in 'uTestPublicMemberWithoutDoc.pas',
  uTestNamingExt in 'uTestNamingExt.pas',
  uTestCustomClassDiscovery in 'uTestCustomClassDiscovery.pas',
  uTestSQLInjectionScore in 'uTestSQLInjectionScore.pas',
  uTestSymbolReferenceIndex in 'uTestSymbolReferenceIndex.pas',
  uTestUnusedLocal in 'uTestUnusedLocal.pas',
  uTestUninitVar in 'uTestUninitVar.pas',
  uTestUninitVarUnicodeIdent in 'uTestUninitVarUnicodeIdent.pas',
  uTestUninitVarPerfQ1 in 'uTestUninitVarPerfQ1.pas',
  uTestUnusedParameter in 'uTestUnusedParameter.pas',
  uTestTautologicalExpr in 'uTestTautologicalExpr.pas',
  uTestDfmMasterDetailUnlinked in 'uTestDfmMasterDetailUnlinked.pas',
  uTestDfmDataModuleSplitHint in 'uTestDfmDataModuleSplitHint.pas',
  uTestSqlDangerousStatement in 'uTestSqlDangerousStatement.pas',
  uTestLowercaseKeyword in 'uTestLowercaseKeyword.pas',
  uTestNoSonarMarker in 'uTestNoSonarMarker.pas',
  uTestEmptyArgumentList in 'uTestEmptyArgumentList.pas',
  uTestInlineAssembly in 'uTestInlineAssembly.pas',
  uTestTrailingCommaArgList in 'uTestTrailingCommaArgList.pas',
  uTestDigitGrouping in 'uTestDigitGrouping.pas',
  uTestCommentedOutCode in 'uTestCommentedOutCode.pas',
  uTestUnitLevelKeywordIndent in 'uTestUnitLevelKeywordIndent.pas',
  uTestRedundantBoolean in 'uTestRedundantBoolean.pas',
  uTestEmptyInterface in 'uTestEmptyInterface.pas',
  uTestInterfaceGuid in 'uTestInterfaceGuid.pas',
  uTestParamNameMismatch in 'uTestParamNameMismatch.pas',
  uTestComparisonPrecedence in 'uTestComparisonPrecedence.pas',
  uTestContextTextCaches in 'uTestContextTextCaches.pas',
  uTestRuleListBox in 'uTestRuleListBox.pas',
  uTestVcsChanges in 'uTestVcsChanges.pas',
  uTestAssertMessage in 'uTestAssertMessage.pas',
  uTestExplicitTObjectInheritance in 'uTestExplicitTObjectInheritance.pas',
  uTestGroupedDeclaration in 'uTestGroupedDeclaration.pas',
  uTestEmptyBlock in 'uTestEmptyBlock.pas',
  uTestExceptOnException in 'uTestExceptOnException.pas',
  uTestConsecutiveSection in 'uTestConsecutiveSection.pas',
  uTestRedundantJump in 'uTestRedundantJump.pas',
  uTestClassPerFile in 'uTestClassPerFile.pas',
  uTestSuperfluousSemicolon in 'uTestSuperfluousSemicolon.pas',
  uTestEmptyFinallyBlock in 'uTestEmptyFinallyBlock.pas',
  uTestAssignedAndAssignedNil in 'uTestAssignedAndAssignedNil.pas',
  uTestFreeAndNilHint in 'uTestFreeAndNilHint.pas',
  uTestAvoidOut in 'uTestAvoidOut.pas',
  uTestEmptyVisibilitySection in 'uTestEmptyVisibilitySection.pas',
  uTestLegacyInitializationSection in 'uTestLegacyInitializationSection.pas',
  uTestPublicField in 'uTestPublicField.pas',
  uTestNestedTry in 'uTestNestedTry.pas',
  uTestCaseStatementSize in 'uTestCaseStatementSize.pas',
  uTestEmptyFile in 'uTestEmptyFile.pas',
  uTestTwiceInheritedCalls in 'uTestTwiceInheritedCalls.pas',
  uTestRedundantParentheses in 'uTestRedundantParentheses.pas',
  uTestConsecutiveVisibility in 'uTestConsecutiveVisibility.pas',
  uTestConstructorWithoutInherited in 'uTestConstructorWithoutInherited.pas',
  uTestDestructorWithoutInherited in 'uTestDestructorWithoutInherited.pas',
  uTestRedundantConditional in 'uTestRedundantConditional.pas',
  uTestIfElseBegin in 'uTestIfElseBegin.pas',
  uTestPointerName in 'uTestPointerName.pas',
  uTestBeginEndRequired in 'uTestBeginEndRequired.pas',
  uTestNestedRoutines in 'uTestNestedRoutines.pas',
  uTestFieldName in 'uTestFieldName.pas',
  uTestTypeName in 'uTestTypeName.pas',
  uTestInterfaceName in 'uTestInterfaceName.pas',
  uTestMethodName in 'uTestMethodName.pas',
  uTestGodClass in 'uTestGodClass.pas',
  uTestFreeWithoutNil in 'uTestFreeWithoutNil.pas',
  uTestMultipleExit in 'uTestMultipleExit.pas',
  uTestLargeClass in 'uTestLargeClass.pas',
  uTestUnsortedUses in 'uTestUnsortedUses.pas',
  uTestMissingUnitHeader in 'uTestMissingUnitHeader.pas',
  uTestFloatEquality in 'uTestFloatEquality.pas',
  uTestExceptInDestructor in 'uTestExceptInDestructor.pas',
  uTestBooleanParam in 'uTestBooleanParam.pas',
  uTestUnusedPrivateMethod in 'uTestUnusedPrivateMethod.pas',
  uTestCanBeClassMethod in 'uTestCanBeClassMethod.pas',
  uTestMissingOverride in 'uTestMissingOverride.pas',
  uTestBoolAlwaysTrue in 'uTestBoolAlwaysTrue.pas',
  uTestConstantReturn in 'uTestConstantReturn.pas',
  uTestManagedResultUninit in 'uTestManagedResultUninit.pas',
  uTestBaselineResolve in 'uTestBaselineResolve.pas',
  uTestHardcodedString in 'uTestHardcodedString.pas',
  uTestUnpairedLock in 'uTestUnpairedLock.pas',
  uTestMoveSizeOfPointer in 'uTestMoveSizeOfPointer.pas',
  uTestWithMultipleTargets in 'uTestWithMultipleTargets.pas',
  uTestGetMemWithoutFreeMem in 'uTestGetMemWithoutFreeMem.pas',
  uTestSetLengthAppendInLoop in 'uTestSetLengthAppendInLoop.pas',
  uTestPointerArithmeticOnString in 'uTestPointerArithmeticOnString.pas',
  uTestEmptyOnHandler in 'uTestEmptyOnHandler.pas',
  uTestStringFromPointer in 'uTestStringFromPointer.pas',
  uTestPointerSubtraction in 'uTestPointerSubtraction.pas',
  uTestRegexStackDepth in 'uTestRegexStackDepth.pas',
  uTestInsecureCryptoAlgorithm in 'uTestInsecureCryptoAlgorithm.pas',
  uTestCommandInjection in 'uTestCommandInjection.pas',
  uTestInsecureRandom in 'uTestInsecureRandom.pas',
  uTestDefaultCaseInCaseStatement in 'uTestDefaultCaseInCaseStatement.pas',
  uTestAssertWithSideEffect in 'uTestAssertWithSideEffect.pas',
  uTestConstStringParameter in 'uTestConstStringParameter.pas',
  uTestCompilerDirectiveScope in 'uTestCompilerDirectiveScope.pas',
  uTestBooleanPropertyNaming in 'uTestBooleanPropertyNaming.pas',
  uTestVariantTypeMisuse in 'uTestVariantTypeMisuse.pas',
  uTestTObjectListWithoutOwnership in 'uTestTObjectListWithoutOwnership.pas',
  uTestAnonMethodCaptureLoopVar in 'uTestAnonMethodCaptureLoopVar.pas',
  uTestCognitiveComplexity in 'uTestCognitiveComplexity.pas',
  uTestThreadFreeOnTerminateWithRef in 'uTestThreadFreeOnTerminateWithRef.pas',
  uTestPathTraversal in 'uTestPathTraversal.pas',
  uTestAttributeFamily in 'uTestAttributeFamily.pas',
  uTestUnusedRoutine in 'uTestUnusedRoutine.pas',
  uTestSuppressionCompleteness in 'uTestSuppressionCompleteness.pas',
  uTestAbstractNotImpl in 'uTestAbstractNotImpl.pas',
  uTestCastAndFree in 'uTestCastAndFree.pas',
  uTestCharToCharPointerCast in 'uTestCharToCharPointerCast.pas',
  uTestDateFormatSettings in 'uTestDateFormatSettings.pas',
  uTestExceptionTooGeneral in 'uTestExceptionTooGeneral.pas',
  uTestIfThenShortCircuit in 'uTestIfThenShortCircuit.pas',
  uTestInheritedMethodEmpty in 'uTestInheritedMethodEmpty.pas',
  uTestInstanceInvokedConstructor in 'uTestInstanceInvokedConstructor.pas',
  uTestIntegerOverflow in 'uTestIntegerOverflow.pas',
  uTestLeakInConstructor in 'uTestLeakInConstructor.pas',
  uTestLongMethod in 'uTestLongMethod.pas',
  uTestLongParamList in 'uTestLongParamList.pas',
  uTestMagicNumbers in 'uTestMagicNumbers.pas',
  uTestMissingFinally in 'uTestMissingFinally.pas',
  uTestMissingRaise in 'uTestMissingRaise.pas',
  uTestNilComparison in 'uTestNilComparison.pas',
  uTestNilDeref in 'uTestNilDeref.pas',
  uTestRaiseOutsideExcept in 'uTestRaiseOutsideExcept.pas',
  uTestRaisingRawException in 'uTestRaisingRawException.pas',
  uTestReRaiseException in 'uTestReRaiseException.pas',
  uTestRoutineResultAssigned in 'uTestRoutineResultAssigned.pas',
  uTestUnicodeToAnsiCast in 'uTestUnicodeToAnsiCast.pas',
  uTestUseAfterFree in 'uTestUseAfterFree.pas',
  uTestClaudePrompt in 'uTestClaudePrompt.pas',
  uTestClaudePromptMarkers in 'uTestClaudePromptMarkers.pas',
  uTestFindingCopyText in 'uTestFindingCopyText.pas',
  uTestHintTextLayout in 'uTestHintTextLayout.pas',
  uTestEditorPerfLog in 'uTestEditorPerfLog.pas',
  uTestHitCacheRepair in 'uTestHitCacheRepair.pas',
  uTestIniComments in 'uTestIniComments.pas',
  uTestPreIndexSinglePass in 'uTestPreIndexSinglePass.pas',
  uTestCompilerMessageParse in 'uTestCompilerMessageParse.pas',
  uTestCompilerMessageStore in 'uTestCompilerMessageStore.pas',
  uTestCompilerMessageActions in 'uTestCompilerMessageActions.pas',
  uTestCompilerMessageResolve in 'uTestCompilerMessageResolve.pas';

{ keep comment here to protect the following conditional from being removed by the IDE when adding a unit }
{$IFNDEF TESTINSIGHT}

var
  runner: ITestRunner;
  results: IRunResults;
  logger: ITestLogger;
  nunitLogger: ITestLogger;
{$ENDIF}

begin
{$IFDEF TESTINSIGHT}
  TestInsight.DUnitX.RunRegisteredTests;
  // Halt(0) legt den Exit-Code auf 0 fest: TestInsight verwirft ihn, die
  // Ergebnisse sind zu diesem Zeitpunkt schon ueber den IPC-Kanal an die
  // IDE gesendet (wie reDelphix.Test.dpr). Halt beendet dabei NICHT
  // sofort: wie das implizite `end.` laeuft es ueber System._Halt0, fuehrt
  // die Finalization-Abschnitte aller Units aus und ueberspringt nur noch
  // offene try/finally-Bloecke (hier keine). Gegen einen Hintergrund-Thread
  // oder ein verstecktes Fenster des TestInsight-Clients, auf das eine
  // Finalization wartet, schuetzt der Aufruf also nicht.
  Halt(0);
{$ELSE}
  try
    // Check command line options, will exit if invalid
    TDUnitX.CheckCommandLine;
    // Create the test runner
    runner := TDUnitX.CreateRunner;
    // Tell the runner to use RTTI to find Fixtures
    runner.UseRTTI := True;
    // Ein Test ohne Assert ist rot - so streng wie TestInsight.DUnitX
    // (RunRegisteredTests setzt FailsOnNoAsserts := True) und wie
    // reDelphix.Test.dpr. Seit TESTINSIGHT nur noch in der gleichnamigen
    // Konfiguration steht, ist dieser Zweig der normale Debug/Release-Lauf;
    // mit False waere derselbe Test hier gruen und unter TestInsight rot.
    runner.FailsOnNoAsserts := True;

    // tell the runner how we will log things
    // Log to the console window if desired
    if TDUnitX.Options.ConsoleMode <> TDunitXConsoleMode.Off then
    begin
      logger
       := TDUnitXConsoleLogger.Create
        (TDUnitX.Options.ConsoleMode = TDunitXConsoleMode.Quiet);
      runner.AddLogger(logger);
    end;
    // Generate an NUnit compatible XML File
    nunitLogger := TDUnitXXMLNUnitFileLogger.Create
      (TDUnitX.Options.XMLOutputFile);
    runner.AddLogger(nunitLogger);

    // Run tests
    results := runner.Execute;
    if not results.AllPassed then
      System.ExitCode := EXIT_ERRORS;

{$IFNDEF CI}
    // We don't want this happening when running under CI.
    if TDUnitX.Options.ExitBehavior = TDUnitXExitBehavior.Pause then
    begin
      System.Write('Done.. press <Enter> key to quit.');
      System.Readln;
    end;
{$ENDIF}
  except
    // Wirft der Runner selbst (Fixture-Konstruktor, RTTI), darf der
    // Prozess nicht mit 0 enden - ein Skriptlauf meldete sonst Erfolg
    // (Review reDelphiX nach Bereichen 2026-10-10, Nit 53).
    on E: Exception do
    begin
      System.Writeln(E.ClassName, ': ', E.Message);
      System.ExitCode := EXIT_ERRORS;
    end;
  end;
{$ENDIF}

end.
