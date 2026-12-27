use std::sync::OnceLock;

use serde_json::Value;

const CONTRACT: &str = include_str!("release-contract.json");

fn contract_value(key: &str) -> &'static str {
    static PARSED: OnceLock<Value> = OnceLock::new();
    PARSED.get_or_init(|| serde_json::from_str(CONTRACT).expect("valid release contract"))[key]
        .as_str()
        .expect("release contract string")
}

pub(crate) fn require_stage(
    identifier: &str,
    product_name: Option<&str>,
    executable: Option<&str>,
) -> Result<(), &'static str> {
    let stage = identifier.strip_prefix(contract_value("stageIdentifierPrefix"));
    if !stage.is_some_and(|suffix| {
        !suffix.is_empty()
            && suffix
                .bytes()
                .all(|byte| byte.is_ascii_lowercase() || byte.is_ascii_digit() || byte == b'-')
    }) || product_name
        .is_some_and(|value| value.eq_ignore_ascii_case(contract_value("productionBundleName")))
        || executable.is_some_and(|value| {
            value.eq_ignore_ascii_case(contract_value("productionExecutableName"))
        })
    {
        return Err(contract_value("productionBlocked"));
    }
    Ok(())
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum HostRole {
    Stage,
    LocalProductTestHost,
}

impl HostRole {
    pub(crate) fn for_configuration(
        product_test_host: bool,
        identifier: &str,
        product_name: Option<&str>,
        executable: Option<&str>,
        bundle_active: bool,
    ) -> Result<Self, &'static str> {
        if !product_test_host {
            require_stage(identifier, product_name, executable)?;
            return Ok(Self::Stage);
        }
        if identifier == contract_value("productionIdentifier")
            && product_name == Some(contract_value("productionBundleName"))
            && executable == Some(contract_value("tauriProductExecutableName"))
            && !bundle_active
        {
            return Ok(Self::LocalProductTestHost);
        }
        Err("The local TestHost link plan requires the canonical Tauri product identity with bundling disabled.")
    }

    pub(crate) fn check_runtime(
        self,
        configured_identifier: &str,
        native_identifier: Option<&str>,
        is_app_bundle: bool,
    ) -> Result<(), &'static str> {
        match self {
            Self::Stage => require_matching_runtime_bundle(
                configured_identifier,
                native_identifier,
                is_app_bundle,
            ),
            Self::LocalProductTestHost
                if is_app_bundle
                    && configured_identifier == contract_value("productionIdentifier")
                    && native_identifier == Some(configured_identifier) =>
            {
                Ok(())
            }
            Self::LocalProductTestHost => {
                Err("The local TestHost executable requires a matching canonical product bundle.")
            }
        }
    }
}

pub(crate) fn require_matching_runtime_bundle(
    configured_identifier: &str,
    native_identifier: Option<&str>,
    is_app_bundle: bool,
) -> Result<(), &'static str> {
    if (is_app_bundle || native_identifier.is_some())
        && native_identifier != Some(configured_identifier)
    {
        return Err("The installed bundle identifier does not match this compiled Tauri stage. Startup refused.");
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stage_and_private_fixture_names_are_separate_from_product_identity() {
        for identifier in [
            "de.agentauthority.tauri-stage",
            "de.agentauthority.tauri-hidden-quit-proof",
        ] {
            assert!(require_stage(identifier, Some("Agent Authority Tauri"), None).is_ok());
        }
        for identifier in [
            "de.agentauthority.observer",
            "de.agentauthority.observer.collector",
            "de.agentauthority.tauri-",
            "de.agentauthority.tauri-Stage",
        ] {
            assert!(require_stage(identifier, None, None).is_err());
        }
        assert!(require_stage(
            "de.agentauthority.tauri-stage",
            Some("agent authority"),
            None
        )
        .is_err());
        assert!(require_stage(
            "de.agentauthority.tauri-stage",
            None,
            Some("AgentAuthorityMac")
        )
        .is_err());
    }

    #[test]
    fn product_test_host_is_an_explicit_unbundled_role() {
        let product = "de.agentauthority.observer";
        let name = Some("Agent Authority");
        let binary = Some("agent-authority-desktop");
        assert_eq!(
            HostRole::for_configuration(true, product, name, binary, false),
            Ok(HostRole::LocalProductTestHost)
        );
        assert!(HostRole::for_configuration(true, product, name, binary, true).is_err());
        assert!(HostRole::for_configuration(false, product, name, binary, false).is_err());
        assert!(HostRole::for_configuration(true, product, name, None, false).is_err());
        assert!(HostRole::for_configuration(true, product, None, binary, false).is_err());
        assert!(
            HostRole::for_configuration(true, product, name, Some("AgentAuthorityMac"), false)
                .is_err()
        );
        assert!(HostRole::for_configuration(
            true,
            "de.agentauthority.tauri-stage",
            name,
            binary,
            false
        )
        .is_err());
        assert!(HostRole::for_configuration(
            true,
            "de.agentauthority.tauri-review",
            name,
            binary,
            false
        )
        .is_err());
        assert_eq!(
            HostRole::for_configuration(
                false,
                "de.agentauthority.tauri-stage",
                Some("Agent Authority Tauri"),
                None,
                true
            ),
            Ok(HostRole::Stage)
        );
    }

    #[test]
    fn a_product_test_host_executable_refuses_standalone_and_review_launches() {
        let role = HostRole::LocalProductTestHost;
        let product = "de.agentauthority.observer";
        assert!(role.check_runtime(product, Some(product), true).is_ok());
        assert!(role.check_runtime(product, Some(product), false).is_err());
        assert!(role.check_runtime(product, None, true).is_err());
        assert!(role
            .check_runtime(product, Some("de.agentauthority.tauri-stage"), true)
            .is_err());
        assert!(role
            .check_runtime(
                "de.agentauthority.tauri-review",
                Some("de.agentauthority.tauri-review"),
                true
            )
            .is_err());
    }

    #[test]
    fn a_rebundled_stage_cannot_use_production_or_another_stage_namespace() {
        let stage = "de.agentauthority.tauri-stage";
        assert!(require_matching_runtime_bundle(stage, Some(stage), true).is_ok());
        assert!(require_matching_runtime_bundle(stage, None, false).is_ok());
        assert!(require_matching_runtime_bundle(stage, None, true).is_err());
        assert!(
            require_matching_runtime_bundle(stage, Some("de.agentauthority.observer"), true)
                .is_err()
        );
        assert!(require_matching_runtime_bundle(
            stage,
            Some("de.agentauthority.tauri-review"),
            true
        )
        .is_err());
    }
}
