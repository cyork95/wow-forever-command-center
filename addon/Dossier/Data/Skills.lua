local _, ns = ...

local U = ns.utils
local C = ns.constants

local Skills = {}

local WEAPON_SKILL_IDS = {
    [43] = true,   -- Swords
    [44] = true,   -- Axes
    [45] = true,   -- Bows
    [46] = true,   -- Guns
    [54] = true,   -- Maces
    [55] = true,   -- Two-Handed Swords
    [136] = true,  -- Staves
    [160] = true,  -- Two-Handed Maces
    [162] = true,  -- Fist Weapons / Unarmed
    [172] = true,  -- Two-Handed Axes
    [173] = true,  -- Daggers
    [176] = true,  -- Thrown
    [226] = true,  -- Crossbows
    [228] = true,  -- Wands
    [229] = true,  -- Polearms
    [3014] = true, -- Feral Combat
}

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then
        return false
    end

    return pcall(fn, ...)
end

local function AddDiagnostic(
    diagnostics,
    message
)
    if type(diagnostics) ~= "table" then
        return
    end

    if not U.IsNonEmptyString(message) then
        return
    end

    U.SafeInsert(
        diagnostics,
        message
    )
end

local function AddGroup(
    groupsByName,
    orderedGroups,
    name
)
    if not U.IsNonEmptyString(name) then
        return nil
    end

    local existing =
        groupsByName[name]

    if existing then
        return existing
    end

    local group = {
        name = name,
        entries = {},
    }

    groupsByName[name] =
        group

    U.SafeInsert(
        orderedGroups,
        group
    )

    return group
end

local function AddProfessionEntry(
    group,
    professionIndex,
    fallbackName,
    diagnostics
)
    professionIndex =
        U.ToSafeNumber(
            professionIndex
        )

    if professionIndex == nil
        or type(group) ~= "table"
    then
        return
    end

    if type(GetProfessionInfo)
        ~= "function"
    then
        AddDiagnostic(
            diagnostics,
            "GetProfessionInfo API unavailable."
        )

        return
    end

    local success,
        name,
        icon,
        rank,
        maxRank,
        numAbilities,
        spellOffset,
        skillLineID,
        skillModifier,
        specializationIndex,
        specializationOffset,
        skillLineName =
        SafeCall(
            GetProfessionInfo,
            professionIndex
        )

    if not success then
        AddDiagnostic(
            diagnostics,
            string.format(
                "GetProfessionInfo failed for profession index %d.",
                professionIndex
            )
        )

        return
    end

    if not U.IsNonEmptyString(name) then
        name =
            fallbackName
    end

    if not U.IsNonEmptyString(name) then
        return
    end

    local entry = {
        name =
            name,

        icon =
            icon,

        rank =
            U.ToSafeNumber(
                rank
            ),

        maxRank =
            U.ToSafeNumber(
                maxRank
            ),

        modifier =
            U.ToSafeNumber(
                skillModifier
            ),

        skillLineID =
            U.ToSafeNumber(
                skillLineID
            ),

        skillLineName =
            U.IsNonEmptyString(
                skillLineName
            )
            and skillLineName
            or nil,

        spellOffset =
            U.ToSafeNumber(
                spellOffset
            ),

        numSpells =
            U.ToSafeNumber(
                numAbilities
            ),

        specializationIndex =
            U.ToSafeNumber(
                specializationIndex
            ),

        specializationOffset =
            U.ToSafeNumber(
                specializationOffset
            ),

        professionIndex =
            professionIndex,
    }

    U.SafeInsert(
        group.entries,
        entry
    )
end

local function RemoveEmptyGroups(
    groups
)
    for index = #groups,
        1,
        -1
    do
        local group =
            groups[index]

        if type(group) ~= "table"
            or type(group.entries)
                ~= "table"
            or #group.entries == 0
        then
            table.remove(
                groups,
                index
            )
        end
    end
end

local function CollectProfessions(
    diagnostics
)
    local groupsByName = {}
    local groups = {}

    if type(GetProfessions)
        ~= "function"
    then
        AddDiagnostic(
            diagnostics,
            "GetProfessions API unavailable."
        )

        return groups
    end

    if type(GetProfessionInfo)
        ~= "function"
    then
        AddDiagnostic(
            diagnostics,
            "GetProfessionInfo API unavailable."
        )

        return groups
    end

    local success,
        profession1,
        profession2,
        archaeology,
        fishing,
        cooking =
        SafeCall(
            GetProfessions
        )

    if not success then
        AddDiagnostic(
            diagnostics,
            "GetProfessions call failed."
        )

        return groups
    end

    local professionGroup =
        AddGroup(
            groupsByName,
            groups,
            C.SKILL_CATEGORY_LABELS.PROFESSIONS
        )

    AddProfessionEntry(
        professionGroup,
        profession1,
        nil,
        diagnostics
    )

    AddProfessionEntry(
        professionGroup,
        profession2,
        nil,
        diagnostics
    )

    local secondaryGroup =
        AddGroup(
            groupsByName,
            groups,
            C.SKILL_CATEGORY_LABELS.SECONDARY
        )

    AddProfessionEntry(
        secondaryGroup,
        archaeology,
        PROFESSIONS_ARCHAEOLOGY,
        diagnostics
    )

    AddProfessionEntry(
        secondaryGroup,
        fishing,
        PROFESSIONS_FISHING,
        diagnostics
    )

    AddProfessionEntry(
        secondaryGroup,
        cooking,
        PROFESSIONS_COOKING,
        diagnostics
    )

    RemoveEmptyGroups(
        groups
    )

    return groups
end

local function CollectWeaponSkills(
    groups,
    diagnostics
)
    if type(groups) ~= "table" then
        return 0
    end

    if type(C_SkillInfo)
        ~= "table"
        or type(
            C_SkillInfo.GetNumSkillLines
        ) ~= "function"
        or type(
            C_SkillInfo.GetSkillLineInfo
        ) ~= "function"
    then
        AddDiagnostic(
            diagnostics,
            "C_SkillInfo weapon skill APIs unavailable."
        )

        return 0
    end

    local success,
        rawSkillLineCount =
        SafeCall(
            C_SkillInfo.GetNumSkillLines
        )

    local skillLineCount =
        success
        and U.ToSafeNumber(
            rawSkillLineCount
        )
        or nil

    if skillLineCount == nil then
        AddDiagnostic(
            diagnostics,
            "C_SkillInfo.GetNumSkillLines call failed."
        )

        return 0
    end

    local weaponGroup = {
        name =
            C.SKILL_CATEGORY_LABELS.WEAPON,

        entries =
            {},
    }

    local seen = {}

    for index = 1,
        skillLineCount
    do
        local infoSuccess,
            skillInfo =
            SafeCall(
                C_SkillInfo.GetSkillLineInfo,
                index
            )

        if infoSuccess
            and type(skillInfo)
                == "table"
            and skillInfo.isHeader
                ~= true
        then
            local skillID =
                U.ToSafeNumber(
                    skillInfo.skillID
                )

            local parentSkillLineID =
                U.ToSafeNumber(
                    skillInfo.parentSkillLineID
                )
                or 0

            if skillID ~= nil
                and WEAPON_SKILL_IDS[
                    skillID
                ]
                and parentSkillLineID == 0
                and not seen[
                    skillID
                ]
            then
                seen[skillID] =
                    true

                local name =
                    U.IsNonEmptyString(
                        skillInfo.name
                    )
                    and skillInfo.name
                    or (
                        "Weapon Skill "
                        .. tostring(
                            skillID
                        )
                    )

                U.SafeInsert(
                    weaponGroup.entries,
                    {
                        name =
                            name,

                        rank =
                            U.ToSafeNumber(
                                skillInfo.rank
                            ),

                        maxRank =
                            U.ToSafeNumber(
                                skillInfo.maxRank
                            ),

                        modifier =
                            U.ToSafeNumber(
                                skillInfo.modifier
                            ),

                        tempPoints =
                            U.ToSafeNumber(
                                skillInfo.tempPoints
                            ),

                        skillLineID =
                            skillID,

                        skillLineCategoryID =
                            U.ToSafeNumber(
                                skillInfo.skillLineCategoryID
                            ),

                        parentSkillLineID =
                            parentSkillLineID,
                    }
                )
            end
        end
    end

    table.sort(
        weaponGroup.entries,
        function(left, right)
            local leftName =
                string.lower(
                    left.name
                    or ""
                )

            local rightName =
                string.lower(
                    right.name
                    or ""
                )

            if leftName ~= rightName then
                return
                    leftName
                    < rightName
            end

            return
                (
                    U.ToSafeNumber(
                        left.skillLineID
                    )
                    or 0
                )
                <
                (
                    U.ToSafeNumber(
                        right.skillLineID
                    )
                    or 0
                )
        end
    )

    if #weaponGroup.entries > 0 then
        U.SafeInsert(
            groups,
            weaponGroup
        )
    end

    return
        #weaponGroup.entries
end

local function IsCoveredGroupName(name)
    return name
            == C.SKILL_CATEGORY_LABELS.PROFESSIONS
        or name
            == C.SKILL_CATEGORY_LABELS.SECONDARY
        or name
            == C.SKILL_CATEGORY_LABELS.WEAPON
end

local function MarkCoveredNames(
    groups,
    covered
)
    for _, group
        in ipairs(groups)
    do
        for _, entry
            in ipairs(
                type(group) == "table"
                    and group.entries
                    or {}
            )
        do
            if type(entry) == "table" then
                if U.IsNonEmptyString(
                    entry.name
                ) then
                    covered[entry.name] =
                        true
                end

                local skillID =
                    U.ToSafeNumber(
                        entry.skillLineID
                    )

                if skillID ~= nil then
                    covered[
                        "id:"
                            .. tostring(
                                skillID
                            )
                    ] =
                        true
                end
            end
        end
    end
end

-- Reads every skill line under its own panel header (classic skill API),
-- expanding collapsed headers first like ProfessionBoard does.
local function ReadClassicPanelLines(
    out
)
    if type(GetNumSkillLines)
            ~= "function"
        or type(GetSkillLineInfo)
            ~= "function"
    then
        return
    end

    if type(ExpandSkillHeader)
        == "function"
    then
        for _ = 1, 8 do
            local ok,
                count =
                pcall(
                    GetNumSkillLines
                )

            if not ok
                or type(count)
                    ~= "number"
            then
                break
            end

            local expanded =
                false

            for index = 1,
                count
            do
                local success,
                    _,
                    isHeader,
                    isExpanded =
                    pcall(
                        GetSkillLineInfo,
                        index
                    )

                if success
                    and isHeader
                    and not isExpanded
                then
                    pcall(
                        ExpandSkillHeader,
                        index
                    )

                    expanded =
                        true

                    break
                end
            end

            if not expanded then
                break
            end
        end
    end

    local ok,
        count =
        pcall(GetNumSkillLines)

    if not ok
        or type(count)
            ~= "number"
    then
        return
    end

    local header = nil

    for index = 1,
        count
    do
        local success,
            name,
            isHeader,
            _,
            rank,
            _,
            modifier,
            maxRank =
            pcall(
                GetSkillLineInfo,
                index
            )

        if success then
            if isHeader then
                header =
                    U.IsNonEmptyString(
                        name
                    )
                    and name
                    or nil
            elseif U.IsNonEmptyString(
                name
            ) then
                U.SafeInsert(
                    out,
                    {
                        header =
                            header
                            or C.SKILL_CATEGORY_LABELS.OTHER,

                        name =
                            name,

                        rank =
                            U.ToSafeNumber(
                                rank
                            ),

                        modifier =
                            U.ToSafeNumber(
                                modifier
                            ),

                        maxRank =
                            U.ToSafeNumber(
                                maxRank
                            ),
                    }
                )
            end
        end
    end
end

-- Reads every skill line under its own panel header (modern C_SkillInfo).
local function ReadModernPanelLines(
    out
)
    if type(C_SkillInfo)
            ~= "table"
        or type(
            C_SkillInfo.GetNumSkillLines
        ) ~= "function"
        or type(
            C_SkillInfo.GetSkillLineInfo
        ) ~= "function"
    then
        return
    end

    local success,
        rawCount =
        SafeCall(
            C_SkillInfo.GetNumSkillLines
        )

    local count =
        success
        and U.ToSafeNumber(
            rawCount
        )
        or nil

    if count == nil then
        return
    end

    local header = nil

    for index = 1,
        count
    do
        local infoSuccess,
            info =
            SafeCall(
                C_SkillInfo.GetSkillLineInfo,
                index
            )

        if infoSuccess
            and type(info)
                == "table"
        then
            if info.isHeader then
                header =
                    U.IsNonEmptyString(
                        info.name
                    )
                    and info.name
                    or nil
            elseif U.IsNonEmptyString(
                info.name
            ) then
                U.SafeInsert(
                    out,
                    {
                        header =
                            header
                            or C.SKILL_CATEGORY_LABELS.OTHER,

                        name =
                            info.name,

                        rank =
                            U.ToSafeNumber(
                                info.rank
                            ),

                        modifier =
                            U.ToSafeNumber(
                                info.modifier
                            ),

                        maxRank =
                            U.ToSafeNumber(
                                info.maxRank
                            ),

                        skillLineID =
                            U.ToSafeNumber(
                                info.skillID
                            ),

                        skillLineCategoryID =
                            U.ToSafeNumber(
                                info.skillLineCategoryID
                            ),

                        parentSkillLineID =
                            U.ToSafeNumber(
                                info.parentSkillLineID
                            ),
                    }
                )
            end
        end
    end
end

-- Emits every remaining panel category (Class Skills, Languages, and any
-- other header the client exposes) under its own panel heading, in client
-- order. Entries already emitted as professions or weapon skills are
-- skipped by name and skill id, and the Professions / Secondary Skills /
-- Weapon Skills groups are never duplicated.
local function CollectPanelGroups(
    groups,
    diagnostics
)
    if type(groups) ~= "table" then
        return 0
    end

    local lines = {}

    ReadClassicPanelLines(
        lines
    )

    ReadModernPanelLines(
        lines
    )

    if #lines == 0 then
        return 0
    end

    local covered = {}

    MarkCoveredNames(
        groups,
        covered
    )

    local groupsByName = {}
    local orderedGroups = {}
    local seen = {}
    local added = 0

    for _, line
        in ipairs(lines)
    do
        local idKey =
            line.skillLineID ~= nil
            and "id:"
                .. tostring(
                    line.skillLineID
                )
            or nil

        if not covered[line.name]
            and not (
                idKey
                and covered[idKey]
            )
            and not IsCoveredGroupName(
                line.header
            )
        then
            local seenKey =
                line.header
                .. "\n"
                .. line.name

            local existing =
                seen[seenKey]

            if existing then
                if existing.rank == nil
                    and line.rank ~= nil
                then
                    existing.rank =
                        line.rank

                    existing.maxRank =
                        line.maxRank

                    existing.modifier =
                        line.modifier
                end
            else
                local group =
                    groupsByName[
                        line.header
                    ]

                if not group then
                    group = {
                        name =
                            line.header,
                        entries =
                            {},
                    }

                    groupsByName[
                        line.header
                    ] =
                        group

                    U.SafeInsert(
                        orderedGroups,
                        group
                    )
                end

                local entry = {
                    name =
                        line.name,

                    rank =
                        line.rank,

                    modifier =
                        line.modifier,

                    maxRank =
                        line.maxRank,

                    skillLineID =
                        line.skillLineID,

                    skillLineCategoryID =
                        line.skillLineCategoryID,

                    parentSkillLineID =
                        line.parentSkillLineID,
                }

                U.SafeInsert(
                    group.entries,
                    entry
                )

                seen[seenKey] =
                    entry

                added =
                    added + 1
            end
        end
    end

    for _, group
        in ipairs(orderedGroups)
    do
        if #group.entries > 0 then
            U.SafeInsert(
                groups,
                group
            )
        end
    end

    if added == 0
        and #lines > 0
    then
        AddDiagnostic(
            diagnostics,
            "Panel skill lines carried no new categories."
        )
    end

    return added
end

function Skills:Collect()
    local diagnostics = {}

    local groups =
        CollectProfessions(
            diagnostics
        )

    local professionEntryCount = 0

    for _, group
        in ipairs(groups)
    do
        if type(group.entries)
            == "table"
        then
            professionEntryCount =
                professionEntryCount
                + #group.entries
        end
    end

    local weaponSkillCount =
        CollectWeaponSkills(
            groups,
            diagnostics
        )

    local panelSkillCount =
        CollectPanelGroups(
            groups,
            diagnostics
        )

    U.SafeInsert(
        diagnostics,
        string.format(
            "Skill groups: %d",
            #groups
        )
    )

    U.SafeInsert(
        diagnostics,
        string.format(
            "Profession entries: %d",
            professionEntryCount
        )
    )

    U.SafeInsert(
        diagnostics,
        string.format(
            "Weapon skill entries: %d",
            weaponSkillCount
        )
    )

    U.SafeInsert(
        diagnostics,
        string.format(
            "Panel skill entries: %d",
            panelSkillCount
        )
    )

    if professionEntryCount == 0
        and weaponSkillCount == 0
        and panelSkillCount == 0
    then
        AddDiagnostic(
            diagnostics,
            "No profession, secondary, weapon, or panel skill entries returned."
        )
    end

    return {
        key =
            C.SECTIONS.SKILLS,

        title =
            C.SECTION_LABELS[
                C.SECTIONS.SKILLS
            ],

        groups =
            groups,

        diagnostics =
            diagnostics,
    }
end

ns:RegisterModule(
    "Data.Skills",
    Skills
)

ns.Data = ns.Data or {}
ns.Data.Skills = Skills