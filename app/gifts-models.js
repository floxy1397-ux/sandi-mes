/* Sandi 2.5 — реестр 3D-рецептов подарков. id подарка = id модели.
   common (1–100) + epic (101–188) + new (20 новых из V25-SPEC §2: 189–208). */
import common from "./gifts-recipes-common.js";
import epic from "./gifts-recipes-epic.js";
import fresh from "./gifts-recipes-new.js";

export const RECIPES = Object.assign({}, common, epic, fresh);
export function getRecipe(id) { return RECIPES[id] || null; }
export function hasModel(id) { return !!RECIPES[id]; }
export const RECIPE_IDS = Object.keys(RECIPES);
