//! Mirror markers for the `veyak-models` types, kept so the bridge code
//! documents which third-party (sibling-crate) types must serialize through
//! the bridge with full transparency rather than as opaque handles.

use flutter_rust_bridge::frb;

#[frb(mirror(ActiveState))]
pub use veyak_models::ActiveState;
#[frb(mirror(AdditionType))]
pub use veyak_models::AdditionType;
#[frb(mirror(ApiKeyAuth))]
pub use veyak_models::ApiKeyAuth;
#[frb(mirror(ApiKeyTarget))]
pub use veyak_models::ApiKeyTarget;
#[frb(mirror(ApiRequest))]
pub use veyak_models::ApiRequest;
#[frb(mirror(ApiResponse))]
pub use veyak_models::ApiResponse;
#[frb(mirror(AppSettings))]
pub use veyak_models::AppSettings;
#[frb(mirror(Assertion))]
pub use veyak_models::Assertion;
#[frb(mirror(AssertionResult))]
pub use veyak_models::AssertionResult;
#[frb(mirror(AuthConfig))]
pub use veyak_models::AuthConfig;
#[frb(mirror(AuthState))]
pub use veyak_models::AuthState;
#[frb(mirror(AuthTokens))]
pub use veyak_models::AuthTokens;
#[frb(mirror(AuthType))]
pub use veyak_models::AuthType;
#[frb(mirror(BasicAuth))]
pub use veyak_models::BasicAuth;
#[frb(mirror(BearerAuth))]
pub use veyak_models::BearerAuth;
#[frb(mirror(BodyMode))]
pub use veyak_models::BodyMode;
#[frb(mirror(Collection))]
pub use veyak_models::Collection;
#[frb(mirror(CollectionTree))]
pub use veyak_models::CollectionTree;
#[frb(mirror(Condition))]
pub use veyak_models::Condition;
#[frb(mirror(ConditionOp))]
pub use veyak_models::ConditionOp;
#[frb(mirror(ConditionRule))]
pub use veyak_models::ConditionRule;
#[frb(mirror(CookieRow))]
pub use veyak_models::CookieRow;
#[frb(mirror(Environment))]
pub use veyak_models::Environment;
#[frb(mirror(EnvironmentVariable))]
pub use veyak_models::EnvironmentVariable;
#[frb(mirror(EnvironmentWithVariables))]
pub use veyak_models::EnvironmentWithVariables;
#[frb(mirror(ExportFormat))]
pub use veyak_models::ExportFormat;
#[frb(mirror(ExtractedValue))]
pub use veyak_models::ExtractedValue;
#[frb(mirror(Folder))]
pub use veyak_models::Folder;
#[frb(mirror(FolderNode))]
pub use veyak_models::FolderNode;
#[frb(mirror(FontSettings))]
pub use veyak_models::FontSettings;
#[frb(mirror(GraphQlArg))]
pub use veyak_models::GraphQlArg;
#[frb(mirror(GraphQlEnumValue))]
pub use veyak_models::GraphQlEnumValue;
#[frb(mirror(GraphQlField))]
pub use veyak_models::GraphQlField;
#[frb(mirror(GraphQlRequest))]
pub use veyak_models::GraphQlRequest;
#[frb(mirror(GraphQlRequestType))]
pub use veyak_models::GraphQlRequestType;
#[frb(mirror(GraphQlResponse))]
pub use veyak_models::GraphQlResponse;
#[frb(mirror(GraphQlSchema))]
pub use veyak_models::GraphQlSchema;
#[frb(mirror(GraphQlSchemaType))]
pub use veyak_models::GraphQlSchemaType;
#[frb(mirror(GraphQlSubscriptionEvent))]
pub use veyak_models::GraphQlSubscriptionEvent;
#[frb(mirror(GraphQlTypeRef))]
pub use veyak_models::GraphQlTypeRef;
#[frb(mirror(GrpcEventType))]
pub use veyak_models::GrpcEventType;
#[frb(mirror(GrpcMethod))]
pub use veyak_models::GrpcMethod;
#[frb(mirror(GrpcMethodType))]
pub use veyak_models::GrpcMethodType;
#[frb(mirror(GrpcRequest))]
pub use veyak_models::GrpcRequest;
#[frb(mirror(GrpcResponse))]
pub use veyak_models::GrpcResponse;
#[frb(mirror(GrpcService))]
pub use veyak_models::GrpcService;
#[frb(mirror(GrpcStreamEvent))]
pub use veyak_models::GrpcStreamEvent;
#[frb(mirror(GrpcStreamType))]
pub use veyak_models::GrpcStreamType;
#[frb(mirror(HistoryEntry))]
pub use veyak_models::HistoryEntry;
#[frb(mirror(HttpMethod))]
pub use veyak_models::HttpMethod;
#[frb(mirror(ImportFormat))]
pub use veyak_models::ImportFormat;
#[frb(mirror(ImportSummary))]
pub use veyak_models::ImportSummary;
#[frb(mirror(KeyValueRow))]
pub use veyak_models::KeyValueRow;
#[frb(mirror(PluginHook))]
pub use veyak_models::PluginHook;
#[frb(mirror(PluginManifest))]
pub use veyak_models::PluginManifest;
#[frb(mirror(PluginRecord))]
pub use veyak_models::PluginRecord;
#[frb(mirror(ProtoFile))]
pub use veyak_models::ProtoFile;
#[frb(mirror(RequestBody))]
pub use veyak_models::RequestBody;
#[frb(mirror(RequestItem))]
pub use veyak_models::RequestItem;
#[frb(mirror(RetryBackoff))]
pub use veyak_models::RetryBackoff;
#[frb(mirror(ScriptLanguage))]
pub use veyak_models::ScriptLanguage;
#[frb(mirror(ScriptTestResult))]
pub use veyak_models::ScriptTestResult;
#[frb(mirror(SetVariable))]
pub use veyak_models::SetVariable;
#[frb(mirror(StatusRule))]
pub use veyak_models::StatusRule;
#[frb(mirror(StepAction))]
pub use veyak_models::StepAction;
#[frb(mirror(StepExtraction))]
pub use veyak_models::StepExtraction;
#[frb(mirror(StepRunResult))]
pub use veyak_models::StepRunResult;
#[frb(mirror(TeardownStatus))]
pub use veyak_models::TeardownStatus;
#[frb(mirror(Theme))]
pub use veyak_models::Theme;
#[frb(mirror(ThemeSyntax))]
pub use veyak_models::ThemeSyntax;
#[frb(mirror(ThemeTokens))]
pub use veyak_models::ThemeTokens;
#[frb(mirror(ThemeUI))]
pub use veyak_models::ThemeUI;
#[frb(mirror(ThemeVariant))]
pub use veyak_models::ThemeVariant;
#[frb(mirror(UploadedFile))]
pub use veyak_models::UploadedFile;
#[frb(mirror(User))]
pub use veyak_models::User;
#[frb(mirror(Workflow))]
pub use veyak_models::Workflow;
#[frb(mirror(WorkflowInput))]
pub use veyak_models::WorkflowInput;
#[frb(mirror(WorkflowNodePos))]
pub use veyak_models::WorkflowNodePos;
#[frb(mirror(WorkflowRun))]
pub use veyak_models::WorkflowRun;
#[frb(mirror(WorkflowRunStatus))]
pub use veyak_models::WorkflowRunStatus;
#[frb(mirror(WorkflowStep))]
pub use veyak_models::WorkflowStep;
#[frb(mirror(Workspace))]
pub use veyak_models::Workspace;
#[frb(mirror(WsEvent))]
pub use veyak_models::WsEvent;
#[frb(mirror(WsSavedMessage))]
pub use veyak_models::WsSavedMessage;
